#!/usr/bin/env bash
set -euo pipefail

# =============================================================================
# IBM Cloud Red Hat OpenShift Virtualization Service (ROVS) — Teardown Script
# =============================================================================
# Tears down the cluster and VPC infrastructure created by deploy-rovs.sh.
#
# ROVS is a MANAGED offering: operators (ODF, OpenShift Virtualization) are
# installed and removed automatically by IBM Cloud — there is nothing to
# manually uninstall. Teardown is: delete the cluster, then delete the VPC.
#
# Usage:
#   export IBMCLOUD_API_KEY="..."
#   chmod +x destroy-rovs.sh
#   ./destroy-rovs.sh
#
# Prerequisites:
#   - ibmcloud CLI with ks and is plugins installed
#   - jq
#   - curl
# =============================================================================

# =============================================================================
# 0. CONFIGURATION (matches deploy-rovs.sh)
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

# Cluster name
CLUSTER_NAME="${CLUSTER_NAME:-${NAME_PREFIX}-cluster}"

# Multi-zone configuration (3 zones required for ODF/ROVS)
# Defaults are region-specific. If you change REGION, also set ZONE_1/ZONE_2/ZONE_3.
ZONES=("${ZONE_1:-${REGION}-1}" "${ZONE_2:-${REGION}-2}" "${ZONE_3:-${REGION}-3}")

# Derived VPC resource names
VPC_NAME="${NAME_PREFIX}-vpc"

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
echo ""
echo "  Region:         ${REGION}"
echo "  Resource Group: ${RESOURCE_GROUP}"
echo ""
echo "  Managed add-ons (ODF, openshift-virtualization) are removed"
echo "  automatically when the cluster is deleted."
echo ""
echo "========================================================"
echo ""
read -r -p "Type 'destroy' to confirm: " CONFIRM
if [[ "$CONFIRM" != "destroy" ]]; then
  echo "Aborted."
  exit 0
fi
echo ""

# =============================================================================
# STEP 1: LOGIN
# =============================================================================

log "===== Step 1: IBM Cloud Login ====="

# Login — ibmcloud reads IBMCLOUD_API_KEY from the environment automatically.
ibmcloud login -r "$REGION"
ibmcloud target -g "$RESOURCE_GROUP"

log "Logged in: region=${REGION}, resource-group=${RESOURCE_GROUP}"

# =============================================================================
# STEP 2: DELETE CLUSTER
# =============================================================================

log "===== Step 2: Delete Cluster ====="

if ibmcloud ks cluster get --cluster "$CLUSTER_NAME" &>/dev/null; then
  log "Deleting cluster: ${CLUSTER_NAME}"
  ibmcloud ks cluster rm --cluster "$CLUSTER_NAME" -f

  log "Waiting for cluster deletion to complete (this can take 15-30 minutes)..."
  attempt=0
  max_attempts=120  # 60 minutes at 30s interval
  while true; do
    if ! ibmcloud ks cluster get --cluster "$CLUSTER_NAME" &>/dev/null; then
      log "Cluster ${CLUSTER_NAME} has been deleted"
      break
    fi
    attempt=$((attempt + 1))
    if [[ $attempt -ge $max_attempts ]]; then
      log "ERROR: Cluster '${CLUSTER_NAME}' is still being deleted after $((max_attempts * 30))s."
      log "VPC teardown was NOT performed to avoid 409 conflicts with an attached cluster."
      log "Re-run this script once the cluster is fully gone."
      exit 1
    fi
    current_state=$(ibmcloud ks cluster get --cluster "$CLUSTER_NAME" --output json 2>/dev/null \
      | jq -r '.state' 2>/dev/null) || current_state="unknown"
    log "  Cluster state: '${current_state}' (attempt ${attempt}/${max_attempts})"
    sleep 30
  done
else
  log "Cluster '${CLUSTER_NAME}' not found — skipping"
fi

# =============================================================================
# STEP 3: DELETE VPC RESOURCES (per-zone, reverse order)
# =============================================================================

log "===== Step 3: Delete VPC Resources ====="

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
# STEP 4: DELETE VPC
# =============================================================================

log "===== Step 4: Delete VPC ====="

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

# Only run when the VPC existed and is now confirmed gone, and only for names that
# start with "<prefix>-", so resources of other deployments are never touched.
VPC_GONE=false
if [[ -n "$VPC_ID" ]]; then
  for _ in 1 2 3 4 5 6; do
    if ! ibmcloud is vpc "$VPC_ID" >/dev/null 2>&1; then
      VPC_GONE=true
      break
    fi
    sleep 10
  done
fi

if [[ "$VPC_GONE" != "true" ]]; then
  log "  VPC '${VPC_NAME}' is not confirmed deleted — skipping the force-delete"
elif [[ -n "$IAM_TOKEN" ]]; then
  ORPHANED_GUIDS=$(ibmcloud resource service-instances --type all -g "$RESOURCE_GROUP" --output json 2>/dev/null \
    | jq -r --arg p "$NAME_PREFIX" '.[] | select((.crn | test("::vpc:|::subnet:|::public-gateway:|::security-group:|::network-acl:|::endpoint-gateway:|::floating-ip:")) and (.name | startswith($p + "-"))) | .guid' \
    2>/dev/null) || true

  if [[ -z "$ORPHANED_GUIDS" ]]; then
    log "  No orphaned VPC entries found"
  else
    while IFS= read -r guid; do
      [[ -z "$guid" ]] && continue
      log "  Force-deleting orphaned RC entry: ${guid}"
      curl -s -X DELETE \
        "https://resource-controller.cloud.ibm.com/v2/resource_instances/${guid}?recursive=true" \
        -H "Authorization: ${IAM_TOKEN}" \
        -H "Content-Type: application/json" >/dev/null 2>&1 || true
    done <<< "$ORPHANED_GUIDS"
    log "  Orphaned VPC entries cleaned up"
  fi
fi

# =============================================================================
# TEARDOWN COMPLETE
# =============================================================================

log "=============================================="
log "  ROVS TEARDOWN COMPLETE"
log "=============================================="
log ""
log "The following resources have been removed:"
log "  - Cluster:                    ${CLUSTER_NAME}"
log "  - VPC:                        ${VPC_NAME}"
log "  - Subnets, PGWs, prefixes:   ${ZONES[*]}"
log ""
log "Managed add-ons (ODF, openshift-virtualization) were removed"
log "automatically by IBM Cloud when the cluster was deleted."
log ""
log "Note: Resource group '${RESOURCE_GROUP}' was NOT deleted."
log "=============================================="
