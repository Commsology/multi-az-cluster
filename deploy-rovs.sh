#!/usr/bin/env bash
set -euo pipefail

# =============================================================================
# IBM Cloud Red Hat OpenShift Virtualization Service (ROVS) — Deployment Script
# =============================================================================
# Prepares VPC infrastructure for a managed ROVS cluster, pauses for
# console-based cluster creation, then verifies the deployed add-ons.
#
# ROVS is a MANAGED offering: the openshift-virtualization add-on
# auto-installs ODF and the virtualization operators at cluster creation.
# Cluster creation itself is console-only — there is no CLI/API create path.
# This script does NOT install operators, ODF, or MTV manually.
#
# Requires: OCP 4.21+
#
# Usage:
#   export IBMCLOUD_API_KEY="..."
#   chmod +x deploy-rovs.sh
#   ./deploy-rovs.sh
#
# Prerequisites:
#   - ibmcloud CLI with ks and is plugins installed
#   - oc CLI
#   - jq
# =============================================================================

# =============================================================================
# 0. CONFIGURATION
# =============================================================================

# IBM Cloud credentials & region
# IBMCLOUD_API_KEY must be exported in the environment — never passed on the CLI.
export IBMCLOUD_API_KEY="${IBMCLOUD_API_KEY:?Set IBMCLOUD_API_KEY environment variable}"

# Supported ROVS regions: us-south, us-east, ca-tor, ca-mon, eu-de
REGION="${REGION:-us-south}"

# Resource group
RESOURCE_GROUP="${RESOURCE_GROUP:-rovs-rg}"

# Naming prefix — all VPC resources derive names from this
NAME_PREFIX="${NAME_PREFIX:-rovs}"

# Cluster name to verify after console creation
CLUSTER_NAME="${CLUSTER_NAME:-${NAME_PREFIX}-cluster}"

# Multi-zone configuration (3 zones required for ODF/ROVS)
# Defaults are region-specific. If you change REGION, also set ZONE_1/ZONE_2/ZONE_3
# (and matching SUBNET_CIDR_1/2/3) for the target region.
ZONES=("${ZONE_1:-${REGION}-1}" "${ZONE_2:-${REGION}-2}" "${ZONE_3:-${REGION}-3}")

# Subnet CIDRs per zone (index-aligned with ZONES)
SUBNET_CIDRS=("${SUBNET_CIDR_1:-10.10.10.0/24}" "${SUBNET_CIDR_2:-10.10.20.0/24}" "${SUBNET_CIDR_3:-10.10.30.0/24}")

# Bare metal flavor — must carry the openshift-vs tag (d-flavor with local NVMe)
# Requires OCP 4.21+ for ROVS.
BM_FLAVOR="${BM_FLAVOR:-bx2d.metal.96x384}"

# Workers per zone (minimum 3 for ODF rack-based failure domains)
WORKERS_PER_ZONE="${WORKERS_PER_ZONE:-3}"

# Derived VPC resource names
VPC_NAME="${NAME_PREFIX}-vpc"
SG_NAME="${NAME_PREFIX}-sg"
ACL_NAME="${NAME_PREFIX}-acl"
RT_NAME="${NAME_PREFIX}-rt"

# Derived IDs (populated during deployment)
VPC_ID=""
declare -A SUBNET_IDS=()
declare -A PGW_IDS=()
SG_ID=""
ACL_ID=""
RT_ID=""

# =============================================================================
# HELPER FUNCTIONS
# =============================================================================

log() {
  echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"
}

# =============================================================================
# STEP 1: LOGIN + RESOURCE GROUP
# =============================================================================

log "===== Step 1: IBM Cloud Login ====="

# Login — ibmcloud reads IBMCLOUD_API_KEY from the environment automatically.
ibmcloud login -r "$REGION"

# Create the resource group if it does not already exist
if ! ibmcloud resource group "$RESOURCE_GROUP" &>/dev/null; then
  log "Creating resource group: ${RESOURCE_GROUP}"
  ibmcloud resource group-create "$RESOURCE_GROUP"
fi

# Target the resource group for all subsequent commands
ibmcloud target -g "$RESOURCE_GROUP"

log "Logged in: region=${REGION}, resource-group=${RESOURCE_GROUP}"

# =============================================================================
# STEP 2: VPC INFRASTRUCTURE (multi-zone)
# =============================================================================

log "===== Step 2: VPC Infrastructure ====="

# ---- Create VPC with manual address prefix management ----
log "Creating VPC: ${VPC_NAME}"
ibmcloud is vpc-create "$VPC_NAME" --address-prefix-management manual

VPC_ID=$(ibmcloud is vpcs --output json | jq -r ".[] | select(.name==\"${VPC_NAME}\") | .id")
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

# ---- Per-zone: address prefix, subnet, public gateway, attachment ----
for i in "${!ZONES[@]}"; do
  zone="${ZONES[$i]}"
  cidr="${SUBNET_CIDRS[$i]}"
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

  SUBNET_IDS["$zone"]=$(ibmcloud is subnets --output json | jq -r ".[] | select(.name==\"${subnet_name}\") | .id")
  log "Zone ${zone}: subnet created (${SUBNET_IDS["$zone"]})"

  log "Zone ${zone}: creating public gateway ${pgw_name}"
  ibmcloud is public-gateway-create "$pgw_name" "$VPC_ID" "$zone"

  PGW_IDS["$zone"]=$(ibmcloud is public-gateways --output json | jq -r ".[] | select(.name==\"${pgw_name}\") | .id")
  log "Zone ${zone}: attaching public gateway (${PGW_IDS["$zone"]})"
  ibmcloud is subnet-update "${SUBNET_IDS["$zone"]}" --pgw "${PGW_IDS["$zone"]}"
done

log "VPC infrastructure complete across ${#ZONES[@]} zones"

# =============================================================================
# STEP 3: PREFLIGHT — VERIFY FLAVOR AVAILABILITY AND openshift-vs TAG
# =============================================================================

log "===== Step 3: Preflight — Flavor Check ====="

for zone in "${ZONES[@]}"; do
  log "Zone ${zone}: checking bare metal flavors..."
  # Output is captured before it is matched: with pipefail, "command | grep -q"
  # can report a failure after a match, because grep closes the pipe early.
  flavors=$(ibmcloud ks flavors --zone "$zone" --provider vpc-gen2 || true)
  if ! grep -q metal <<<"$flavors"; then
    log "ERROR: No metal flavors found in zone ${zone}. Cannot continue."
    exit 1
  fi

  log "Zone ${zone}: verifying flavor '${BM_FLAVOR}' has openshift-vs support..."
  flavor_info=$(ibmcloud ks flavor get --zone "$zone" --flavor "$BM_FLAVOR" --provider vpc-gen2 --output json 2>/dev/null || true)

  if [[ -z "$flavor_info" ]]; then
    log "ERROR: Flavor '${BM_FLAVOR}' not found in zone ${zone}."
    exit 1
  fi

  if ! grep -qi "openshift-vs" <<<"$flavor_info"; then
    log "ERROR: Flavor '${BM_FLAVOR}' in zone ${zone} does not carry the openshift-vs tag."
    log "       ROVS requires an openshift-vs d-flavor (local NVMe). Check available flavors with:"
    log "       ibmcloud ks flavors --zone ${zone} --provider vpc-gen2 | grep metal"
    exit 1
  fi

  log "Zone ${zone}: flavor '${BM_FLAVOR}' OK (openshift-vs tag confirmed)"
done

log "Preflight complete — flavor checks passed for all ${#ZONES[@]} zones"

# =============================================================================
# STEP 4: CONSOLE-CREATE PAUSE
# =============================================================================

log "===== Step 4: Console Cluster Creation ====="

if ibmcloud ks cluster get --cluster "$CLUSTER_NAME" &>/dev/null; then
  log "Cluster '${CLUSTER_NAME}' already exists — skipping console-create step."
else
  log ""
  log "======================================================================="
  log "  ACTION REQUIRED: Create the ROVS cluster in the IBM Cloud console"
  log "======================================================================="
  log ""
  log "  ROVS cluster creation is console-only. No CLI/API path exists."
  log ""
  log "  Steps:"
  log "  1. In the IBM Cloud console (https://cloud.ibm.com), go to Infrastructure > OpenShift virtualization > Create cluster"
  log "  2. Set OpenShift version to 4.21 or later"
  log "  3. Select storage: ODF (built-in)"
  log "  4. Select VPC:     ${VPC_NAME}"
  log "  5. Select subnets: one per zone (${ZONES[*]})"
  log "  6. Select flavor:  ${BM_FLAVOR}  (openshift-vs, local NVMe)"
  log "  7. Set workers per zone: ${WORKERS_PER_ZONE}"
  log "  8. Name the cluster: ${CLUSTER_NAME}"
  log "  9. Click 'Create' and wait until the cluster shows Normal/Ready"
  log "     (provisioning typically takes 30 to 45 minutes)"
  log ""
  log "  VPC subnets created by this script:"
  for zone in "${ZONES[@]}"; do
    log "    ${zone}: ${NAME_PREFIX}-subnet-${zone} (${SUBNET_IDS["$zone"]:-<id pending>})"
  done
  log ""
  log "======================================================================="
  log ""

  read -r -p "Press Enter once the cluster shows Normal/Ready in the console..."
fi

# =============================================================================
# STEP 5: VERIFICATION
# =============================================================================

log "===== Step 5: Verification ====="

# Configure oc/kubectl access
log "Fetching cluster credentials..."
ibmcloud ks cluster config --cluster "$CLUSTER_NAME" --admin

# Verify nodes are Ready
log "Node status:"
oc get nodes

# Verify managed add-ons (expect openshift-virtualization)
addon_ls=$(ibmcloud ks cluster addon ls --cluster "$CLUSTER_NAME")
log "Installed add-ons:"; echo "$addon_ls"

if ! grep -q "openshift-virtualization" <<<"$addon_ls"; then
  log "WARNING: openshift-virtualization add-on not yet listed. It may still be installing."
fi

# Verify OpenShift Virtualization operator CSV (installed by the add-on)
log "OpenShift Virtualization CSVs (openshift-cnv):"
oc get csv -n openshift-cnv

# Verify HyperConverged CR (created by the add-on)
log "HyperConverged CR:"
oc get hyperconverged -n openshift-cnv

# Verify ODF StorageCluster (installed by the add-on)
log "ODF StorageCluster:"
oc get storagecluster -n openshift-storage

# Verify the virtualization StorageClass is present
log "Checking virtualization StorageClass..."
if oc get storageclass ocs-storagecluster-ceph-rbd-virtualization &>/dev/null; then
  log "StorageClass ocs-storagecluster-ceph-rbd-virtualization: FOUND"
else
  log "WARNING: StorageClass ocs-storagecluster-ceph-rbd-virtualization not yet available."
  log "         ODF may still be initialising. Re-run: oc get sc | grep ocs"
fi

# =============================================================================
# FINAL SUMMARY
# =============================================================================

log "=============================================="
log "  ROVS DEPLOYMENT COMPLETE"
log "=============================================="
log ""
log "Cluster:         ${CLUSTER_NAME}"
log "Region:          ${REGION}"
log "Resource Group:  ${RESOURCE_GROUP}"
log "Zones:           ${ZONES[*]}"
log "Workers/Zone:    ${WORKERS_PER_ZONE}"
log "Flavor:          ${BM_FLAVOR}"
log ""
log "--- VPC ---"
log "VPC:             ${VPC_NAME} (${VPC_ID})"
log "Security Group:  ${SG_NAME} (${SG_ID})"
log "Network ACL:     ${ACL_NAME} (${ACL_ID})"
log "Routing Table:   ${RT_NAME} (${RT_ID})"
for zone in "${ZONES[@]}"; do
  log "Subnet (${zone}): ${NAME_PREFIX}-subnet-${zone} (${SUBNET_IDS["$zone"]:-<unknown>})"
  log "PGW    (${zone}): ${NAME_PREFIX}-pgw-${zone} (${PGW_IDS["$zone"]:-<unknown>})"
done
log ""
log "--- Managed Add-ons (installed by ROVS at cluster creation) ---"
log "openshift-virtualization   ODF, CNV, HyperConverged"
log ""
log "--- Useful verification commands ---"
log "  oc get nodes -o wide"
log "  ibmcloud ks cluster addon ls --cluster ${CLUSTER_NAME}"
log "  oc get csv -n openshift-cnv"
log "  oc get hyperconverged -n openshift-cnv"
log "  oc get storagecluster -n openshift-storage"
log "  oc get sc | grep ocs"
log ""
log "=============================================="
