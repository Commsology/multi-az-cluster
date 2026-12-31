#!/usr/bin/env bash
set -euo pipefail

# =============================================================================
# Multi-Zone OpenShift Virtualization on IBM Cloud — CLI Teardown
# =============================================================================
# Tears down the full stack created by deploy-roksv.sh in reverse order:
#   1. Transit Gateway connection
#   2. VMs
#   3. MTV (ForkliftController, subscription, CSV, namespace)
#   4. OpenShift Virtualization (HyperConverged, subscription, CSV, namespace)
#   5. ODF add-on
#   6. OpenShift cluster (wait for deletion)
#   7. VPC resources (per-zone: PGW detach, PGW, subnet, address prefix)
#   8. VPC
#   9. Service instances (COS, Monitoring, Logging, Secrets Manager)
#  10. Key Protect (root key, then instance)
#  11. IAM authorization policy
#
# Usage:
#   chmod +x destroy-roksv.sh
#   ./destroy-roksv.sh
#
# Prerequisites:
#   - ibmcloud CLI with oc, is, kp, tg plugins
#   - oc CLI
#   - jq
# =============================================================================

# =============================================================================
# 0. CONFIGURATION (matches deploy-roksv.sh)
# =============================================================================

# IBM Cloud credentials & region
IBMCLOUD_API_KEY="${IBMCLOUD_API_KEY:?Set IBMCLOUD_API_KEY environment variable}"
REGION="us-south"
RESOURCE_GROUP="ocp-virt-mz-rg"

# Naming prefix (all resources derive names from this)
NAME_PREFIX="ocp-virt-mz"

# Cluster configuration
CLUSTER_NAME="${NAME_PREFIX}-cluster"

# Multi-zone configuration
ZONES=(us-south-1 us-south-2 us-south-3)

# Transit Gateway
TGW_ID="${TGW_ID:?Set TGW_ID to the ID of your Transit Gateway}"
TGW_CONN_NAME="${NAME_PREFIX}-tgw-conn"

# VPC resource names
VPC_NAME="${NAME_PREFIX}-vpc"

# Supporting service names
COS_NAME="${NAME_PREFIX}-cos"
KP_NAME="${NAME_PREFIX}-kp"
KP_ROOT_KEY_NAME="${NAME_PREFIX}-root-key"
SM_NAME="${NAME_PREFIX}-sm"
LOGGING_NAME="${NAME_PREFIX}-logging"
MONITORING_NAME="${NAME_PREFIX}-monitoring"

# =============================================================================
# HELPER FUNCTIONS
# =============================================================================

log() {
  echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*"
}

# =============================================================================
# CONFIRMATION PROMPT
# =============================================================================

echo ""
echo "========================================================"
echo "  WARNING: DESTRUCTIVE OPERATION"
echo "========================================================"
echo ""
echo "This script will permanently destroy the following resources:"
echo ""
echo "  Cluster:        ${CLUSTER_NAME}"
echo "  VPC:            ${VPC_NAME}"
echo "  Zones:          ${ZONES[*]}"
echo "  COS:            ${COS_NAME}"
echo "  Key Protect:    ${KP_NAME}"
echo "  Secrets Mgr:    ${SM_NAME}"
echo "  Logging:        ${LOGGING_NAME}"
echo "  Monitoring:     ${MONITORING_NAME}"
echo "  TGW Connection: ${TGW_CONN_NAME}"
echo ""
echo "  Region:         ${REGION}"
echo "  Resource Group: ${RESOURCE_GROUP}"
echo ""
echo "========================================================"
echo ""
read -p "Type 'destroy' to confirm: " CONFIRM
if [[ "$CONFIRM" != "destroy" ]]; then
  echo "Aborted."
  exit 0
fi
echo ""

# =============================================================================
# STEP 1: LOGIN
# =============================================================================

log "===== Step 1: IBM Cloud Login ====="

export IBMCLOUD_API_KEY
ibmcloud login -r "$REGION"
ibmcloud target -g "$RESOURCE_GROUP"

log "Logged in to region=${REGION}, resource-group=${RESOURCE_GROUP}"

# =============================================================================
# STEP 2: DELETE TRANSIT GATEWAY CONNECTION
# =============================================================================

log "===== Step 2: Delete Transit Gateway Connection ====="

TGW_CONN_ID=$(ibmcloud tg connections "$TGW_ID" --output json 2>/dev/null \
  | jq -r ".[] | select(.name==\"${TGW_CONN_NAME}\") | .id" 2>/dev/null) || true

if [[ -n "$TGW_CONN_ID" ]]; then
  log "Deleting Transit Gateway connection: ${TGW_CONN_NAME} (${TGW_CONN_ID})"
  ibmcloud tg connection-delete "$TGW_ID" "$TGW_CONN_ID" -f || true
else
  log "Transit Gateway connection '${TGW_CONN_NAME}' not found — skipping"
fi

# =============================================================================
# STEP 3: DELETE VMs
# =============================================================================

log "===== Step 3: Delete VMs ====="

# Configure oc access (may fail if cluster is already gone)
if ibmcloud oc cluster get --cluster "$CLUSTER_NAME" &>/dev/null; then
  ibmcloud oc cluster config --cluster "$CLUSTER_NAME" --admin 2>/dev/null || true

  log "Deleting all VirtualMachines..."
  oc delete vm --all -A --timeout=120s 2>/dev/null || true
  log "VMs deleted (or none existed)"

  # ===========================================================================
  # STEP 4: REMOVE MTV
  # ===========================================================================

  log "===== Step 4: Remove MTV ====="

  log "Deleting ForkliftController..."
  oc delete forkliftcontroller forklift-controller -n openshift-mtv --timeout=120s 2>/dev/null || true

  log "Deleting MTV subscription..."
  oc delete subscription mtv-operator -n openshift-mtv 2>/dev/null || true

  # Delete all CSVs in the namespace (operator version may vary)
  MTV_CSVS=$(oc get csv -n openshift-mtv -o jsonpath='{.items[*].metadata.name}' 2>/dev/null) || true
  for csv in $MTV_CSVS; do
    log "Deleting MTV CSV: ${csv}"
    oc delete csv "$csv" -n openshift-mtv 2>/dev/null || true
  done

  log "Deleting openshift-mtv namespace..."
  oc delete namespace openshift-mtv --timeout=300s 2>/dev/null || true

  log "MTV removed"

  # ===========================================================================
  # STEP 5: REMOVE OPENSHIFT VIRTUALIZATION
  # ===========================================================================

  log "===== Step 5: Remove OpenShift Virtualization ====="

  log "Deleting HyperConverged CR..."
  oc delete hyperconverged kubevirt-hyperconverged -n openshift-cnv --timeout=300s 2>/dev/null || true

  log "Deleting CNV subscription..."
  oc delete subscription hco-operatorhub -n openshift-cnv 2>/dev/null || true

  # Delete all CSVs in the namespace
  CNV_CSVS=$(oc get csv -n openshift-cnv -o jsonpath='{.items[*].metadata.name}' 2>/dev/null) || true
  for csv in $CNV_CSVS; do
    log "Deleting CNV CSV: ${csv}"
    oc delete csv "$csv" -n openshift-cnv 2>/dev/null || true
  done

  log "Deleting openshift-cnv namespace..."
  oc delete namespace openshift-cnv --timeout=300s 2>/dev/null || true

  log "OpenShift Virtualization removed"

  # ===========================================================================
  # STEP 6: DISABLE ODF ADD-ON
  # ===========================================================================

  log "===== Step 6: Disable ODF Add-on ====="

  ibmcloud oc cluster addon disable openshift-data-foundation -c "$CLUSTER_NAME" -f 2>/dev/null || true

  log "ODF add-on disabled"

else
  log "Cluster '${CLUSTER_NAME}' not found — skipping Steps 3-6 (VMs, MTV, CNV, ODF)"
fi

# =============================================================================
# STEP 7: DELETE CLUSTER
# =============================================================================

log "===== Step 7: Delete Cluster ====="

if ibmcloud oc cluster get --cluster "$CLUSTER_NAME" &>/dev/null; then
  log "Deleting cluster: ${CLUSTER_NAME}"
  ibmcloud oc cluster rm --cluster "$CLUSTER_NAME" -f

  log "Waiting for cluster deletion to complete (this can take 15-30 minutes)..."
  attempt=0
  max_attempts=120  # 60 minutes at 30s interval
  while true; do
    if ! ibmcloud oc cluster get --cluster "$CLUSTER_NAME" &>/dev/null; then
      log "Cluster ${CLUSTER_NAME} has been deleted"
      break
    fi
    attempt=$((attempt + 1))
    if [[ $attempt -ge $max_attempts ]]; then
      log "WARNING: Cluster deletion still in progress after $((max_attempts * 30))s"
      log "Continuing with remaining teardown — VPC resource deletions may fail if cluster still exists"
      break
    fi
    current_state=$(ibmcloud oc cluster get --cluster "$CLUSTER_NAME" --output json 2>/dev/null \
      | jq -r '.state' 2>/dev/null) || current_state="unknown"
    log "  Cluster state: '${current_state}' (attempt ${attempt}/${max_attempts})"
    sleep 30
  done
else
  log "Cluster '${CLUSTER_NAME}' not found — skipping"
fi

# =============================================================================
# STEP 8: DELETE VPC RESOURCES (per-zone, reverse order)
# =============================================================================

log "===== Step 8: Delete VPC Resources ====="

VPC_ID=$(ibmcloud is vpcs --output json 2>/dev/null \
  | jq -r ".[] | select(.name==\"${VPC_NAME}\") | .id" 2>/dev/null) || true

if [[ -n "$VPC_ID" ]]; then
  for zone in "${ZONES[@]}"; do
    subnet_name="${NAME_PREFIX}-subnet-${zone}"
    pgw_name="${NAME_PREFIX}-pgw-${zone}"
    prefix_name="${NAME_PREFIX}-prefix-${zone}"

    # ---- Look up subnet ID ----
    SUBNET_ID=$(ibmcloud is subnets --output json 2>/dev/null \
      | jq -r ".[] | select(.name==\"${subnet_name}\") | .id" 2>/dev/null) || true

    if [[ -n "$SUBNET_ID" ]]; then
      # ---- Detach public gateway from subnet ----
      log "Zone ${zone}: detaching public gateway from subnet ${subnet_name}"
      ibmcloud is subnet-update "$SUBNET_ID" --pgw "" 2>/dev/null || true

      # ---- Delete subnet ----
      log "Zone ${zone}: deleting subnet ${subnet_name}"
      ibmcloud is subnet-delete "$SUBNET_ID" -f 2>/dev/null || true

      # Wait briefly for subnet deletion to propagate
      sleep 5
    else
      log "Zone ${zone}: subnet '${subnet_name}' not found — skipping"
    fi

    # ---- Delete public gateway ----
    PGW_ID=$(ibmcloud is public-gateways --output json 2>/dev/null \
      | jq -r ".[] | select(.name==\"${pgw_name}\") | .id" 2>/dev/null) || true

    if [[ -n "$PGW_ID" ]]; then
      log "Zone ${zone}: deleting public gateway ${pgw_name}"
      ibmcloud is public-gateway-delete "$PGW_ID" -f 2>/dev/null || true
    else
      log "Zone ${zone}: public gateway '${pgw_name}' not found — skipping"
    fi

    # ---- Delete address prefix ----
    ADDR_PREFIX_ID=$(ibmcloud is vpc-address-prefixes "$VPC_ID" --output json 2>/dev/null \
      | jq -r ".[] | select(.name==\"${prefix_name}\") | .id" 2>/dev/null) || true

    if [[ -n "$ADDR_PREFIX_ID" ]]; then
      log "Zone ${zone}: deleting address prefix ${prefix_name}"
      ibmcloud is vpc-address-prefix-delete "$VPC_ID" "$ADDR_PREFIX_ID" -f 2>/dev/null || true
    else
      log "Zone ${zone}: address prefix '${prefix_name}' not found — skipping"
    fi
  done
else
  log "VPC '${VPC_NAME}' not found — skipping per-zone resource cleanup"
fi

# =============================================================================
# STEP 9: DELETE VPC
# =============================================================================

log "===== Step 9: Delete VPC ====="

if [[ -n "$VPC_ID" ]]; then
  log "Deleting VPC: ${VPC_NAME} (${VPC_ID})"
  ibmcloud is vpc-delete "$VPC_ID" -f 2>/dev/null || true
else
  log "VPC '${VPC_NAME}' not found — skipping"
fi

# ---- Force-delete orphaned VPC resource controller entries ----
# When cluster deletion cascades through VPC resources, the RC entries can
# linger as "active" even though the underlying infrastructure is gone.
# These orphaned records block resource group deletion. The RC REST API
# succeeds where the CLI (which calls the VPC broker) returns 422.
log "Cleaning up orphaned VPC resource controller entries..."
IAM_TOKEN=$(ibmcloud iam oauth-tokens --output json 2>/dev/null | jq -r '.iam_token') || true

# Only run when the VPC existed and is now confirmed gone: the VPC list was read
# and no longer holds its ID. A failed lookup does not count as gone.
VPC_GONE=false
if [[ -n "$VPC_ID" ]]; then
  for _ in 1 2 3 4 5 6; do
    if ibmcloud is vpcs --output json 2>/dev/null \
      | jq -e --arg id "$VPC_ID" 'type == "array" and all(.[]; .id != $id)' >/dev/null 2>&1; then
      VPC_GONE=true
      break
    fi
    sleep 10
  done
fi

if [[ "$VPC_GONE" != "true" ]]; then
  log "  VPC '${VPC_NAME}' is not confirmed deleted — skipping the force-delete"
elif [[ -n "$IAM_TOKEN" ]]; then
  # Scope force-deletion to resources this stack created (name starts with
  # "<prefix>-") so a shared resource group's unrelated VPC resources are never
  # touched, and surface non-2xx responses instead of swallowing them.
  ORPHANED_GUIDS=$(ibmcloud resource service-instances --type all -g "$RESOURCE_GROUP" --output json 2>/dev/null \
    | jq -r --arg p "$NAME_PREFIX" '.[] | select((.crn | test("::vpc:|::subnet:|::public-gateway:|::security-group:|::network-acl:|::endpoint-gateway:|::floating-ip:")) and (.name | startswith($p + "-"))) | .guid' 2>/dev/null) || true

  for guid in $ORPHANED_GUIDS; do
    log "  Force-deleting orphaned RC entry: ${guid}"
    http_code=$(curl -s -o /dev/null -w '%{http_code}' -X DELETE \
      "https://resource-controller.cloud.ibm.com/v2/resource_instances/${guid}?recursive=true" \
      -H "Authorization: ${IAM_TOKEN}" \
      -H "Content-Type: application/json") || http_code="000"
    if [[ "$http_code" =~ ^2 ]]; then
      log "    deleted (HTTP ${http_code})"
    else
      log "    WARNING: delete returned HTTP ${http_code} for ${guid} — investigate manually (it may belong to another stack)"
    fi
  done

  if [[ -z "$ORPHANED_GUIDS" ]]; then
    log "  No orphaned VPC entries found"
  else
    log "  Orphaned VPC entries cleaned up"
  fi
fi

# =============================================================================
# STEP 10: DELETE SERVICE INSTANCES
# =============================================================================

log "===== Step 10: Delete Service Instances ====="

for svc in "$COS_NAME" "$MONITORING_NAME" "$LOGGING_NAME" "$SM_NAME"; do
  if ibmcloud resource service-instance "$svc" &>/dev/null; then
    log "Deleting service instance: ${svc}"
    ibmcloud resource service-instance-delete "$svc" -f --recursive || true
  else
    log "Service instance '${svc}' not found — skipping"
  fi
done

log "Service instances deleted"

# =============================================================================
# STEP 11: DELETE KEY PROTECT
# =============================================================================

log "===== Step 11: Delete Key Protect ====="

KP_INSTANCE_ID=$(ibmcloud resource service-instance "$KP_NAME" --output json 2>/dev/null \
  | jq -r '.[0].guid' 2>/dev/null) || true

if [[ -n "$KP_INSTANCE_ID" ]]; then
  # Delete ALL keys first — ODF cluster encryption creates ~25 additional keys
  # beyond the root key we provisioned; KP instance cannot be deleted while keys exist
  ibmcloud kp region-set "$REGION"

  ALL_KEY_IDS=$(ibmcloud kp keys --instance-id "$KP_INSTANCE_ID" --output json 2>/dev/null \
    | jq -r '.[].id' 2>/dev/null) || true

  key_count=0
  for key_id in $ALL_KEY_IDS; do
    key_count=$((key_count + 1))
    log "Deleting key ${key_count}: ${key_id}"
    ibmcloud kp key delete "$key_id" --instance-id "$KP_INSTANCE_ID" -f 2>/dev/null || true
  done

  if [[ $key_count -eq 0 ]]; then
    log "No keys found in Key Protect instance"
  else
    log "Deleted ${key_count} key(s) from Key Protect"
  fi

  # Delete Key Protect instance
  log "Deleting Key Protect instance: ${KP_NAME}"
  ibmcloud resource service-instance-delete "$KP_NAME" -f --recursive || true
else
  log "Key Protect instance '${KP_NAME}' not found — skipping"
fi

# =============================================================================
# STEP 12: DELETE IAM AUTHORIZATION POLICY
# =============================================================================

log "===== Step 12: Delete IAM Authorization Policy ====="

# Delete only the policy whose target is the Key Protect instance deleted in step 11.
# Other containers-kubernetes -> kms policies in the account are left alone.
if [[ -z "$KP_INSTANCE_ID" ]]; then
  log "Key Protect instance GUID unknown — skipping, to avoid deleting another policy"
else
  AUTH_POLICY_IDS=$(ibmcloud iam authorization-policies --output json 2>/dev/null \
    | jq -r --arg g "$KP_INSTANCE_ID" '.[] | select(.source_service_name=="containers-kubernetes" and .target_service_name=="kms" and ([.resources[]?.attributes[]? | select(.name=="serviceInstance") | .value] | index($g))) | .id' 2>/dev/null) || true
  AUTH_POLICY_COUNT=$(printf '%s\n' "$AUTH_POLICY_IDS" | grep -c . || true)
  if [[ "$AUTH_POLICY_COUNT" -eq 0 ]]; then
    log "IAM authorization policy (containers-kubernetes -> ${KP_NAME}) not found — skipping"
  elif [[ "$AUTH_POLICY_COUNT" -gt 1 ]]; then
    log "ERROR: ${AUTH_POLICY_COUNT} authorization policies match Key Protect instance ${KP_INSTANCE_ID}. Delete the right one by hand."
    exit 1
  else
    log "Deleting IAM authorization policy: ${AUTH_POLICY_IDS}"
    ibmcloud iam authorization-policy-delete "$AUTH_POLICY_IDS" -f || true
  fi
fi

# =============================================================================
# TEARDOWN COMPLETE
# =============================================================================

log "=============================================="
log "  TEARDOWN COMPLETE"
log "=============================================="
log ""
log "The following resources have been removed:"
log "  - Transit Gateway connection: ${TGW_CONN_NAME}"
log "  - Cluster:                    ${CLUSTER_NAME}"
log "  - VPC:                        ${VPC_NAME}"
log "  - Subnets, PGWs, prefixes:   ${ZONES[*]}"
log "  - COS:                        ${COS_NAME}"
log "  - Key Protect:                ${KP_NAME}"
log "  - Secrets Manager:            ${SM_NAME}"
log "  - Logging:                    ${LOGGING_NAME}"
log "  - Monitoring:                 ${MONITORING_NAME}"
log "  - IAM auth policy:            containers-kubernetes -> kms"
log ""
log "Note: Resource group '${RESOURCE_GROUP}' was NOT deleted."
log "=============================================="
