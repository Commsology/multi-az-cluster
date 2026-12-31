#!/usr/bin/env bash
set -euo pipefail

# =============================================================================
# Multi-Zone OpenShift Virtualization on IBM Cloud — CLI Deployment
# =============================================================================
# Deploys a 3-zone bare metal OpenShift cluster with:
#   - ODF (local NVMe, KMS encryption, encryption in transit, NFS)
#   - OpenShift Virtualization (KubeVirt/HyperConverged)
#   - Migration Toolkit for Virtualization (MTV/Forklift)
#   - Transit Gateway connectivity
#
# Usage:
#   chmod +x deploy-roksv.sh
#   ./deploy-roksv.sh
#
# Prerequisites:
#   - ibmcloud CLI with oc, is, kp, secrets-manager, tg plugins
#   - oc CLI
#   - jq
#   - curl (Step 4 uses REST API for multi-zone cluster creation)
#   - KP_SERVICE_API_KEY: API key of a Service ID. Grant that Service ID Reader
#     access to the Key Protect instance after step 3 creates it, while the
#     cluster builds
# =============================================================================

# =============================================================================
# 0. CONFIGURATION
# =============================================================================

# IBM Cloud credentials & region
IBMCLOUD_API_KEY="${IBMCLOUD_API_KEY:?Set IBMCLOUD_API_KEY environment variable}"
REGION="us-south"
RESOURCE_GROUP="ocp-virt-mz-rg"

# Naming prefix (all resources derive names from this)
NAME_PREFIX="ocp-virt-mz"

# Cluster configuration
CLUSTER_NAME="${NAME_PREFIX}-cluster"
OCP_VERSION="4.20_openshift"
BM_FLAVOR="bx2d.metal.96x384"
WORKERS_PER_ZONE=1
CNI="OVNKubernetes"  # Required for OpenShift Virtualization — must be set at creation

# Multi-zone configuration
ZONES=(us-south-1 us-south-2 us-south-3)
declare -A SUBNET_CIDRS=(
  [us-south-1]=10.20.10.0/24
  [us-south-2]=10.20.20.0/24
  [us-south-3]=10.20.30.0/24
)

# Transit Gateway
TGW_ID="${TGW_ID:?Set TGW_ID to the ID of your Transit Gateway}"

# VPC resource names
VPC_NAME="${NAME_PREFIX}-vpc"
SG_NAME="${NAME_PREFIX}-sg"
ACL_NAME="${NAME_PREFIX}-acl"
RT_NAME="${NAME_PREFIX}-rt"

# Supporting service names
COS_NAME="${NAME_PREFIX}-cos"
KP_NAME="${NAME_PREFIX}-kp"
KP_ROOT_KEY_NAME="${NAME_PREFIX}-root-key"
SM_NAME="${NAME_PREFIX}-sm"
SM_SECRET_GROUP="${NAME_PREFIX}-secret-group"
LOGGING_NAME="${NAME_PREFIX}-logging"
MONITORING_NAME="${NAME_PREFIX}-monitoring"

# ODF configuration (matches bx2d-metal NVMe specs: 8 x 3.2TB drives)
ODF_VERSION="4.20.0"  # Add-on version for OpenShift 4.20 (available range >=4.20.0 <4.22.0)
OSD_SIZE="2980Gi"
NUM_OF_OSD="8"
OSD_STORAGE_CLASS="localblock"
AUTO_DISCOVER_DEVICES="true"
BILLING_TYPE="advanced"
RESOURCE_PROFILE="balanced"
WORKER_NODES="all"

# ODF storage features
ENABLE_NFS="true"
IGNORE_NOOBAA="true"   # NooBaa KMS integration has a bug on fresh installs; not needed for VM workloads
DISABLE_NOOBAA_LB="true"
USE_CEPH_RBD_DEFAULT="false"
ADD_SINGLE_REPLICA_POOL="false"

# ODF encryption
CLUSTER_ENCRYPTION="true"
ENCRYPTION_IN_TRANSIT="true"

# ODF node management
TAINT_NODES="false"

# MTV configuration
MTV_CHANNEL="release-v2.11"  # release-v2.7 no longer in catalog; v2.11 is latest

# Derived IDs (populated during deployment)
VPC_ID=""
declare -A SUBNET_IDS=()
declare -A PGW_IDS=()
SG_ID=""
ACL_ID=""
RT_ID=""
COS_CRN=""
KP_CRN=""
KP_INSTANCE_ID=""
KP_ROOT_KEY_ID=""
SM_CRN=""
SM_INSTANCE_ID=""
SM_SECRET_GROUP_ID=""
LOGGING_INSTANCE_ID=""
MONITORING_INSTANCE_ID=""
VPC_CRN=""

# =============================================================================
# HELPER FUNCTIONS
# =============================================================================

log() {
  echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"
}

wait_for_state() {
  local description=$1
  local command=$2
  local target_state=$3
  local interval=${4:-30}
  local max_attempts=${5:-360}  # 3 hours at 30s interval

  log "Waiting for ${description} to reach state '${target_state}'..."
  local attempt=0
  while true; do
    local current_state
    current_state=$(eval "$command") || true
    if [[ "$current_state" == "$target_state" ]]; then
      log "${description} reached state '${target_state}'"
      return 0
    fi
    attempt=$((attempt + 1))
    if [[ $attempt -ge $max_attempts ]]; then
      log "ERROR: ${description} did not reach '${target_state}' after $((max_attempts * interval))s (current: '${current_state}')"
      return 1
    fi
    log "  Current state: '${current_state}' (attempt ${attempt}/${max_attempts})"
    sleep "$interval"
  done
}

# =============================================================================
# CHECK THE KEY PROTECT SERVICE KEY (before anything is created)
# =============================================================================

# ODF stores this key in a cluster-visible Secret (step 6), so it must be a
# dedicated Service ID API key with Reader-only access to Key Protect, not the
# account-owning deploy key. There is no fallback. The Key Protect instance does
# not exist yet: step 3 creates it, and the access is granted then.
if [[ -z "${KP_SERVICE_API_KEY:-}" ]]; then
  log "ERROR: KP_SERVICE_API_KEY is not set. Create a Service ID and export KP_SERVICE_API_KEY with its API key. After step 3 creates the '${KP_NAME}' Key Protect instance, grant the Service ID Reader-only access to it."
  exit 1
fi
if [[ "$KP_SERVICE_API_KEY" == "$IBMCLOUD_API_KEY" ]]; then
  log "ERROR: KP_SERVICE_API_KEY must differ from IBMCLOUD_API_KEY. The cluster-visible secret must not hold the deploy key."
  exit 1
fi

# =============================================================================
# STEP 1: LOGIN
# =============================================================================

log "===== Step 1: IBM Cloud Login ====="

# Login without resource group first
export IBMCLOUD_API_KEY
ibmcloud login -r "$REGION"

# Create resource group if it doesn't exist
if ! ibmcloud resource group "$RESOURCE_GROUP" &>/dev/null; then
  log "Creating resource group: ${RESOURCE_GROUP}"
  ibmcloud resource group-create "$RESOURCE_GROUP"
fi

# Target the resource group
ibmcloud target -g "$RESOURCE_GROUP"

log "Logged in to region=${REGION}, resource-group=${RESOURCE_GROUP}"

# =============================================================================
# STEP 2: VPC INFRASTRUCTURE (multi-zone)
# =============================================================================

log "===== Step 2: VPC Infrastructure ====="

# ---- Create VPC with manual address prefix management ----
log "Creating VPC: ${VPC_NAME}"
ibmcloud is vpc-create "$VPC_NAME" --address-prefix-management manual

VPC_ID=$(ibmcloud is vpcs --output json | jq -r ".[] | select(.name==\"${VPC_NAME}\") | .id")
VPC_CRN=$(ibmcloud is vpcs --output json | jq -r ".[] | select(.name==\"${VPC_NAME}\") | .crn")
log "VPC created: ${VPC_ID}"

# ---- Rename default Security Group ----
DEFAULT_SG_ID=$(ibmcloud is vpc "$VPC_ID" --output json | jq -r '.default_security_group.id')
ibmcloud is security-group-update "$DEFAULT_SG_ID" --name "$SG_NAME"
SG_ID=$DEFAULT_SG_ID
log "Security Group renamed: ${SG_NAME} (${SG_ID})"

# ---- Rename default Network ACL ----
DEFAULT_ACL_ID=$(ibmcloud is vpc "$VPC_ID" --output json | jq -r '.default_network_acl.id')
ibmcloud is network-acl-update "$DEFAULT_ACL_ID" --name "$ACL_NAME"
ACL_ID=$DEFAULT_ACL_ID
log "Network ACL renamed: ${ACL_NAME} (${ACL_ID})"

# ---- Rename default Routing Table ----
DEFAULT_RT_ID=$(ibmcloud is vpc "$VPC_ID" --output json | jq -r '.default_routing_table.id')
ibmcloud is vpc-routing-table-update "$VPC_ID" "$DEFAULT_RT_ID" --name "$RT_NAME"
RT_ID=$DEFAULT_RT_ID
log "Routing Table renamed: ${RT_NAME} (${RT_ID})"

# ---- Per-zone: address prefix, subnet, public gateway ----
for zone in "${ZONES[@]}"; do
  cidr="${SUBNET_CIDRS[$zone]}"
  prefix_name="${NAME_PREFIX}-prefix-${zone}"
  subnet_name="${NAME_PREFIX}-subnet-${zone}"
  pgw_name="${NAME_PREFIX}-pgw-${zone}"

  log "Zone ${zone}: creating address prefix ${prefix_name} (${cidr})"
  ibmcloud is vpc-address-prefix-create "$prefix_name" "$VPC_ID" "$zone" "$cidr"

  log "Zone ${zone}: creating subnet ${subnet_name}"
  ibmcloud is subnet-create "$subnet_name" "$VPC_ID" \
    --zone "$zone" \
    --ipv4-cidr-block "$cidr" \
    --acl "$ACL_ID" \
    --rt "$RT_ID"

  SUBNET_IDS[$zone]=$(ibmcloud is subnets --output json | jq -r ".[] | select(.name==\"${subnet_name}\") | .id")
  log "Zone ${zone}: subnet created (${SUBNET_IDS[$zone]})"

  log "Zone ${zone}: creating public gateway ${pgw_name}"
  ibmcloud is public-gateway-create "$pgw_name" "$VPC_ID" "$zone"

  PGW_IDS[$zone]=$(ibmcloud is public-gateways --output json | jq -r ".[] | select(.name==\"${pgw_name}\") | .id")
  log "Zone ${zone}: attaching public gateway (${PGW_IDS[$zone]})"
  ibmcloud is subnet-update "${SUBNET_IDS[$zone]}" --pgw "${PGW_IDS[$zone]}"
done

log "VPC infrastructure complete across ${#ZONES[@]} zones"

# =============================================================================
# STEP 3: SUPPORTING SERVICES
# =============================================================================

log "===== Step 3: Supporting Services ====="

# ---- Cloud Object Storage (global) ----
log "Creating COS instance: ${COS_NAME}"
ibmcloud resource service-instance-create "$COS_NAME" cloud-object-storage standard global \
  -d premium-global-deployment

COS_CRN=$(ibmcloud resource service-instance "$COS_NAME" --output json | jq -r '.[0].crn')
log "COS created: ${COS_CRN}"

# ---- Key Protect ----
log "Creating Key Protect: ${KP_NAME}"
ibmcloud resource service-instance-create "$KP_NAME" kms tiered-pricing "$REGION"

KP_CRN=$(ibmcloud resource service-instance "$KP_NAME" --output json | jq -r '.[0].crn')
KP_INSTANCE_ID=$(ibmcloud resource service-instance "$KP_NAME" --output json | jq -r '.[0].guid')
log "Key Protect created: ${KP_INSTANCE_ID}"
log "ACTION: Grant the Service ID of KP_SERVICE_API_KEY Reader access to Key Protect instance ${KP_INSTANCE_ID} (${KP_NAME}) now. ODF uses the key after the cluster is ready."

# ---- Key Protect root key ----
log "Creating root key: ${KP_ROOT_KEY_NAME}"
ibmcloud kp region-set "$REGION"
ibmcloud kp key create "$KP_ROOT_KEY_NAME" --instance-id "$KP_INSTANCE_ID"

KP_ROOT_KEY_ID=$(ibmcloud kp keys --instance-id "$KP_INSTANCE_ID" --output json | jq -r ".[] | select(.name==\"${KP_ROOT_KEY_NAME}\") | .id")
log "Root key created: ${KP_ROOT_KEY_ID}"

# ---- IAM authorization: OpenShift -> Key Protect ----
log "Creating IAM authorization policy: containers-kubernetes -> kms"
ibmcloud iam authorization-policy-create containers-kubernetes kms Reader \
  --target-service-instance-id "$KP_INSTANCE_ID"

# ---- Secrets Manager ----
log "Creating Secrets Manager: ${SM_NAME} (takes 5-10 minutes to provision)"
ibmcloud resource service-instance-create "$SM_NAME" secrets-manager standard "$REGION"

wait_for_state "Secrets Manager" \
  "ibmcloud resource service-instance ${SM_NAME} --output json | jq -r '.[0].state'" \
  "active" 30 40

SM_CRN=$(ibmcloud resource service-instance "$SM_NAME" --output json | jq -r '.[0].crn')
SM_INSTANCE_ID=$(ibmcloud resource service-instance "$SM_NAME" --output json | jq -r '.[0].guid')
log "Secrets Manager active: ${SM_INSTANCE_ID}"

# ---- Secrets Manager secret group ----
log "Creating secret group: ${SM_SECRET_GROUP}"
ibmcloud secrets-manager secret-group-create \
  --instance-id "$SM_INSTANCE_ID" \
  --name "$SM_SECRET_GROUP" \
  --description "Secret group for OpenShift Virtualization multi-zone cluster"

SM_SECRET_GROUP_ID=$(ibmcloud secrets-manager secret-groups --instance-id "$SM_INSTANCE_ID" --output json \
  | jq -r ".secret_groups[] | select(.name==\"${SM_SECRET_GROUP}\") | .id")
log "Secret group created: ${SM_SECRET_GROUP_ID}"

# ---- Logging (IBM Cloud Logs) ----
log "Creating Logging instance: ${LOGGING_NAME}"
ibmcloud resource service-instance-create "$LOGGING_NAME" logs standard "$REGION"

LOGGING_INSTANCE_ID=$(ibmcloud resource service-instance "$LOGGING_NAME" --output json | jq -r '.[0].guid')
log "Logging created: ${LOGGING_INSTANCE_ID}"

# ---- Monitoring (IBM Cloud Monitoring) ----
log "Creating Monitoring instance: ${MONITORING_NAME}"
ibmcloud resource service-instance-create "$MONITORING_NAME" sysdig-monitor graduated-tier "$REGION"

MONITORING_INSTANCE_ID=$(ibmcloud resource service-instance "$MONITORING_NAME" --output json | jq -r '.[0].guid')
log "Monitoring created: ${MONITORING_INSTANCE_ID}"

log "All supporting services created"

# =============================================================================
# STEP 4: CREATE OPENSHIFT CLUSTER (multi-zone)
# =============================================================================

log "===== Step 4: Create OpenShift Cluster ====="

# Build the zones array for the API (all zones at once = 1 worker/zone meets min 2)
ZONES_JSON="["
for i in "${!ZONES[@]}"; do
  zone="${ZONES[$i]}"
  [[ $i -gt 0 ]] && ZONES_JSON+=","
  ZONES_JSON+="{\"id\":\"${zone}\",\"subnetID\":\"${SUBNET_IDS[$zone]}\"}"
done
ZONES_JSON+="]"

# Get IAM token and resource group ID for the API call
IAM_TOKEN=$(ibmcloud iam oauth-tokens --output json | jq -r '.iam_token')
RESOURCE_GROUP_ID=$(ibmcloud resource group "$RESOURCE_GROUP" --output json | jq -r '.[0].id // .id')

log "Creating cluster: ${CLUSTER_NAME} via REST API (all ${#ZONES[@]} zones, ${WORKERS_PER_ZONE} worker/zone)"
log "  CNI: ${CNI} (required for OpenShift Virtualization)"

# Use the REST API to create cluster with all zones in a single call
# CLI only supports one --zone; the API accepts a zones array
API_RESPONSE=$(curl -s -X POST "https://containers.cloud.ibm.com/global/v2/vpc/createCluster" \
  -H "Authorization: ${IAM_TOKEN}" \
  -H "X-Auth-Resource-Group: ${RESOURCE_GROUP_ID}" \
  -H "Content-Type: application/json" \
  -d @- << EOF
{
  "name": "${CLUSTER_NAME}",
  "kubeVersion": "${OCP_VERSION}",
  "provider": "vpc-gen2",
  "podSubnet": "172.30.0.0/16",
  "serviceSubnet": "172.21.0.0/16",
  "cosInstanceCRN": "${COS_CRN}",
  "networkPlugin": "${CNI}",
  "disablePublicServiceEndpoint": false,
  "disableOutboundTrafficProtection": true,
  "workerPool": {
    "name": "default",
    "flavor": "${BM_FLAVOR}",
    "vpcID": "${VPC_ID}",
    "workerCount": ${WORKERS_PER_ZONE},
    "operatingSystem": "RHCOS",
    "workerVolumeEncryption": {
      "kmsInstanceID": "${KP_INSTANCE_ID}",
      "workerVolumeCRKID": "${KP_ROOT_KEY_ID}"
    },
    "zones": ${ZONES_JSON}
  }
}
EOF
)

# Check for errors
if echo "$API_RESPONSE" | jq -e '.code' &>/dev/null; then
  log "ERROR: Cluster creation failed:"
  echo "$API_RESPONSE" | jq .
  exit 1
fi

CLUSTER_ID=$(echo "$API_RESPONSE" | jq -r '.clusterID // .id // empty')
log "Cluster create accepted: ${CLUSTER_ID:-see response}"
echo "$API_RESPONSE" | jq .

# Wait for cluster to reach normal state (bare metal takes 2-3 hours)
wait_for_state "Cluster ${CLUSTER_NAME}" \
  "ibmcloud oc cluster get --cluster ${CLUSTER_NAME} --output json | jq -r '.state'" \
  "normal" 60 240

log "Cluster ${CLUSTER_NAME} is ready"

# =============================================================================
# STEP 5: POST-CLUSTER SETUP
# =============================================================================

log "===== Step 5: Post-Cluster Setup ====="

# Configure kubectl/oc access
log "Configuring oc/kubectl access"
ibmcloud oc cluster config --cluster "$CLUSTER_NAME" --admin

# Verify connection
oc get nodes
oc get clusterversion

# Register Secrets Manager with the cluster (retry — can fail with ERCGSG if SM isn't fully ready)
log "Registering Secrets Manager with cluster"
for attempt in 1 2 3 4 5; do
  if ibmcloud oc ingress instance register \
    --cluster "$CLUSTER_NAME" \
    --crn "$SM_CRN" \
    --is-default; then
    log "Secrets Manager registered successfully"
    break
  fi
  if [[ $attempt -eq 5 ]]; then
    log "ERROR: Secrets Manager registration failed after ${attempt} attempts"
    exit 1
  fi
  log "SM registration attempt ${attempt} failed, retrying in 30s..."
  sleep 30
done

# Disable VPC Block CSI Driver (not needed with ODF local storage)
log "Disabling VPC Block CSI Driver addon"
ibmcloud oc cluster addon disable vpc-block-csi-driver -c "$CLUSTER_NAME" -f

log "Post-cluster setup complete"

# =============================================================================
# STEP 6: KMS SECRET FOR ODF ENCRYPTION
# =============================================================================

log "===== Step 6: KMS Secret for ODF Encryption ====="

# Create openshift-storage namespace
oc create namespace openshift-storage --dry-run=client -o yaml | oc apply -f -

# Create KMS secret with the Key Protect credentials checked before step 1.
KP_API_KEY_B64=$(echo -n "$KP_SERVICE_API_KEY" | base64)
KP_ROOT_KEY_B64=$(echo -n "$KP_ROOT_KEY_ID" | base64)

cat << EOF | oc apply -f -
apiVersion: v1
kind: Secret
metadata:
  name: ibm-kp-secret
  namespace: openshift-storage
type: Opaque
data:
  IBM_KP_SERVICE_API_KEY: ${KP_API_KEY_B64}
  IBM_KP_CUSTOMER_ROOT_KEY: ${KP_ROOT_KEY_B64}
EOF

oc get secret ibm-kp-secret -n openshift-storage
log "KMS secret created"

# =============================================================================
# STEP 7: ENABLE ODF ADD-ON
# =============================================================================

log "===== Step 7: Enable ODF Add-on ====="

ibmcloud oc cluster addon enable openshift-data-foundation \
  -c "$CLUSTER_NAME" \
  --version "$ODF_VERSION" \
  --param "odfDeploy=true" \
  --param "osdSize=${OSD_SIZE}" \
  --param "numOfOsd=${NUM_OF_OSD}" \
  --param "osdStorageClassName=${OSD_STORAGE_CLASS}" \
  --param "autoDiscoverDevices=${AUTO_DISCOVER_DEVICES}" \
  --param "billingType=${BILLING_TYPE}" \
  --param "resourceProfile=${RESOURCE_PROFILE}" \
  --param "workerNodes=${WORKER_NODES}" \
  --param "enableNFS=${ENABLE_NFS}" \
  --param "ignoreNoobaa=${IGNORE_NOOBAA}" \
  --param "disableNoobaaLB=${DISABLE_NOOBAA_LB}" \
  --param "useCephRBDAsDefaultStorageClass=${USE_CEPH_RBD_DEFAULT}" \
  --param "addSingleReplicaPool=${ADD_SINGLE_REPLICA_POOL}" \
  --param "clusterEncryption=${CLUSTER_ENCRYPTION}" \
  --param "encryptionInTransit=${ENCRYPTION_IN_TRANSIT}" \
  --param "hpcsEncryption=${CLUSTER_ENCRYPTION}" \
  --param "hpcsSecretName=ibm-kp-secret" \
  --param "hpcsInstanceId=${KP_INSTANCE_ID}" \
  --param "hpcsServiceName=${KP_NAME}" \
  --param "hpcsBaseUrl=https://${REGION}.kms.cloud.ibm.com" \
  --param "hpcsTokenUrl=https://iam.cloud.ibm.com/oidc/token" \
  --param "taintNodes=${TAINT_NODES}"

# Wait for ODF StorageCluster to reach Ready phase (15-30 minutes)
log "Waiting for ODF StorageCluster to reach 'Ready'..."
wait_for_state "ODF StorageCluster" \
  "oc get storagecluster ocs-storagecluster -n openshift-storage -o jsonpath='{.status.phase}' 2>/dev/null || echo 'Pending'" \
  "Ready" 30 120

log "ODF add-on enabled and ready"

# =============================================================================
# STEP 8: VERIFY ODF FEATURES
# =============================================================================

log "===== Step 8: Verify ODF Features ====="

# Verify encryption in transit
log "Checking encryption in transit (msgr2 secure mode)..."
oc get storagecluster ocs-storagecluster -n openshift-storage -o yaml | grep -A5 'network:' || true

# Verify NFS
log "Checking NFS storage class..."
oc get cephnfs -n openshift-storage || true
oc get storageclass ocs-storagecluster-ceph-nfs || true

# Verify cluster encryption
log "Checking cluster encryption (KMS)..."
oc get storagecluster ocs-storagecluster -n openshift-storage -o yaml | grep -A10 encryption || true

# Verify virtualization storage class
log "Checking virtualization storage class..."
oc get storageclass ocs-storagecluster-ceph-rbd-virtualization

# List all ODF storage classes
log "All ODF storage classes:"
oc get storageclass | grep -E 'ocs|noobaa' || true

log "ODF verification complete"

# =============================================================================
# STEP 9: INSTALL OPENSHIFT VIRTUALIZATION
# =============================================================================

log "===== Step 9: Install OpenShift Virtualization ====="

# Create namespace, OperatorGroup, and Subscription
cat << 'EOF' | oc apply -f -
apiVersion: v1
kind: Namespace
metadata:
  name: openshift-cnv
---
apiVersion: operators.coreos.com/v1
kind: OperatorGroup
metadata:
  name: kubevirt-hyperconverged-group
  namespace: openshift-cnv
spec:
  targetNamespaces:
    - openshift-cnv
---
apiVersion: operators.coreos.com/v1alpha1
kind: Subscription
metadata:
  name: hco-operatorhub
  namespace: openshift-cnv
spec:
  source: redhat-operators
  sourceNamespace: openshift-marketplace
  name: kubevirt-hyperconverged
  channel: "stable"
EOF

# Wait for the CSV to reach Succeeded
log "Waiting for OpenShift Virtualization operator CSV..."
wait_for_state "CNV operator CSV" \
  "oc get csv -n openshift-cnv -o jsonpath='{.items[0].status.phase}' 2>/dev/null || echo 'Pending'" \
  "Succeeded" 30 40

# Deploy HyperConverged CR
log "Deploying HyperConverged CR..."
cat << 'EOF' | oc apply -f -
apiVersion: hco.kubevirt.io/v1beta1
kind: HyperConverged
metadata:
  name: kubevirt-hyperconverged
  namespace: openshift-cnv
spec:
  featureGates:
    enableCommonBootImageImport: true
  evictionStrategy: LiveMigrate
  liveMigrationConfig:
    completionTimeoutPerGiB: 800
    parallelMigrationsPerCluster: 5
    parallelOutboundMigrationsPerNode: 2
    progressTimeout: 150
    bandwidthPerMigration: 0Mi
  virtualMachineOptions:
    disableFreePageReporting: false
EOF

# Wait for HyperConverged to be Available
log "Waiting for HyperConverged to become Available..."
wait_for_state "HyperConverged" \
  "oc get hyperconverged kubevirt-hyperconverged -n openshift-cnv -o jsonpath='{.status.conditions[?(@.type==\"Available\")].status}' 2>/dev/null || echo 'False'" \
  "True" 30 40

log "OpenShift Virtualization installed"

# =============================================================================
# STEP 10: INSTALL MIGRATION TOOLKIT FOR VIRTUALIZATION (MTV)
# =============================================================================

log "===== Step 10: Install MTV ====="

# Create namespace and OperatorGroup
cat << 'EOF' | oc apply -f -
apiVersion: v1
kind: Namespace
metadata:
  name: openshift-mtv
---
apiVersion: operators.coreos.com/v1
kind: OperatorGroup
metadata:
  name: migration
  namespace: openshift-mtv
spec:
  targetNamespaces:
    - openshift-mtv
EOF

# Create Subscription (uses variable for channel)
cat << EOF | oc apply -f -
apiVersion: operators.coreos.com/v1alpha1
kind: Subscription
metadata:
  name: mtv-operator
  namespace: openshift-mtv
spec:
  channel: ${MTV_CHANNEL}
  installPlanApproval: Automatic
  name: mtv-operator
  source: redhat-operators
  sourceNamespace: openshift-marketplace
EOF

# Wait for MTV CSV to reach Succeeded
log "Waiting for MTV operator CSV..."
wait_for_state "MTV operator CSV" \
  "oc get csv -n openshift-mtv -o jsonpath='{.items[0].status.phase}' 2>/dev/null || echo 'Pending'" \
  "Succeeded" 30 40

# Deploy ForkliftController
log "Deploying ForkliftController CR..."
cat << 'EOF' | oc apply -f -
apiVersion: forklift.konveyor.io/v1beta1
kind: ForkliftController
metadata:
  name: forklift-controller
  namespace: openshift-mtv
spec:
  olm_managed: true
EOF

# Wait for ForkliftController to become Successful
log "Waiting for ForkliftController..."
wait_for_state "ForkliftController" \
  "oc get forkliftcontroller forklift-controller -n openshift-mtv -o jsonpath='{.status.conditions[?(@.type==\"Successful\")].status}' 2>/dev/null || echo 'False'" \
  "True" 30 40

log "MTV installed"

# =============================================================================
# STEP 11: TRANSIT GATEWAY CONNECTION
# =============================================================================

log "===== Step 11: Transit Gateway Connection ====="

TGW_CONN_NAME="${NAME_PREFIX}-tgw-conn"

log "Creating Transit Gateway connection: ${TGW_CONN_NAME}"
ibmcloud tg connection-create "$TGW_ID" \
  --name "$TGW_CONN_NAME" \
  --network-type vpc \
  --network-id "$VPC_CRN"

log "Transit Gateway connection created"

# =============================================================================
# FINAL SUMMARY
# =============================================================================

log "=============================================="
log "  DEPLOYMENT COMPLETE"
log "=============================================="
log ""
log "Cluster:          ${CLUSTER_NAME}"
log "Region:           ${REGION}"
log "Zones:            ${ZONES[*]}"
log "CNI:              ${CNI}"
log "Workers/Zone:     ${WORKERS_PER_ZONE}"
log "Flavor:           ${BM_FLAVOR}"
log ""
log "--- VPC ---"
log "VPC:              ${VPC_NAME} (${VPC_ID})"
log "Security Group:   ${SG_NAME} (${SG_ID})"
log "Network ACL:      ${ACL_NAME} (${ACL_ID})"
log "Routing Table:    ${RT_NAME} (${RT_ID})"
for zone in "${ZONES[@]}"; do
  log "Subnet (${zone}): ${NAME_PREFIX}-subnet-${zone} (${SUBNET_IDS[$zone]})"
  log "PGW    (${zone}): ${NAME_PREFIX}-pgw-${zone} (${PGW_IDS[$zone]})"
done
log ""
log "--- Services ---"
log "COS:              ${COS_NAME}"
log "Key Protect:      ${KP_NAME} (${KP_INSTANCE_ID})"
log "Root Key:         ${KP_ROOT_KEY_NAME} (${KP_ROOT_KEY_ID})"
log "Secrets Manager:  ${SM_NAME} (${SM_INSTANCE_ID})"
log "Logging:          ${LOGGING_NAME} (${LOGGING_INSTANCE_ID})"
log "Monitoring:       ${MONITORING_NAME} (${MONITORING_INSTANCE_ID})"
log ""
log "--- ODF ---"
log "Version:          ${ODF_VERSION}"
log "OSD Size:         ${OSD_SIZE}"
log "OSDs/Node:        ${NUM_OF_OSD}"
log "Encryption:       at-rest=${CLUSTER_ENCRYPTION}, in-transit=${ENCRYPTION_IN_TRANSIT}"
log ""
log "--- Operators ---"
log "OpenShift Virt:   openshift-cnv"
log "MTV:              openshift-mtv (channel: ${MTV_CHANNEL})"
log ""
log "--- Transit Gateway ---"
log "TGW ID:           ${TGW_ID}"
log "Connection:       ${TGW_CONN_NAME}"
log ""
log "=============================================="
log "  VERIFICATION COMMANDS"
log "=============================================="
log ""
log "  oc get nodes -o wide                          # 3 bare metal nodes, 3 zones"
log "  oc get storagecluster -n openshift-storage     # ODF Ready"
log "  oc get sc | grep ocs                           # ODF storage classes"
log "  oc get csv -n openshift-cnv                    # Virtualization Succeeded"
log "  oc get csv -n openshift-mtv                    # MTV Succeeded"
log "  ibmcloud tg connections ${TGW_ID}              # VPC connection attached"
log ""
