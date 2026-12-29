# Prepare tools and variables for a multi-zone ROKS-V cluster

Install the CLIs, set the variables that every later chapter reads, add two helper functions and sign in to IBM Cloud with a resource group for the cluster.

By the end of this tutorial you will have:

- the IBM Cloud CLI with five plugins, `oc`, `kubectl` and `jq` installed;
- a block of shell variables that names every resource of the multi-zone deployment;
- the helper functions `log` and `wait_for_state`;
- a signed-in IBM Cloud session targeting the resource group `ocp-virt-mz-rg` in `us-south`.

This chapter builds nothing in IBM Cloud except the resource group.

![The tools, the variable block and the helper functions feed a signed-in IBM Cloud session that targets the resource group ocp-virt-mz-rg in us-south.](images/31-prepare-the-tools-and-variables-for-a-multi-zone-cluster.drawio.svg)

[Download the editable diagram](images/31-prepare-the-tools-and-variables-for-a-multi-zone-cluster.drawio.svg) to open it in draw.io. Bold labels with a number are prepared in this chapter.

1. The CLI, five plugins, oc, kubectl and jq (steps 1 and 2).
2. The variable block and the helper functions log and wait_for_state (steps 3 to 5).
3. The signed-in session that targets the resource group (step 6).

## Before you begin

- You read [Understand multi-zone OpenShift Virtualization on ROKS-V](30-understand-multi-zone-openshift-virtualization.md).
- You have an IBM Cloud account and an API key that can create VPC, cluster and service resources.
- The commands are for a Linux shell with bash 4 or later. Associative arrays (`declare -A`) need bash 4.
- Chapters 32 to 40 run in the same shell session as this chapter. Put the variable block in a file and `source` it in a new session.

## Terms used in this tutorial

- **IBM Cloud CLI plugin:** an add-on to `ibmcloud` that adds a command group. `container-service` adds `ibmcloud oc`, `vpc-infrastructure` adds `ibmcloud is`, `key-protect` adds `ibmcloud kp`, `secrets-manager` adds `ibmcloud secrets-manager` and `tg` adds `ibmcloud tg`.
- **Resource group:** a container for IBM Cloud resources. Access policies and billing apply to it.
- **Name prefix:** the string `ocp-virt-mz` that starts the name of every resource, so you can find them.
- **Associative array:** a bash variable that maps keys to values. `SUBNET_CIDRS` maps a zone to a CIDR.
- **Placeholder in angle brackets or `your-...-here`:** a value you replace once. `TGW_ID` is the only one in this chapter.

## Step 1: Install the IBM Cloud CLI and its plugins

Install `ibmcloud`, then the five plugins. The plugins give the commands for clusters, VPC, Key Protect, Secrets Manager and Transit Gateway.

```bash
curl -fsSL https://clis.cloud.ibm.com/install/linux | sh

ibmcloud plugin install container-service
ibmcloud plugin install vpc-infrastructure
ibmcloud plugin install key-protect
ibmcloud plugin install secrets-manager
ibmcloud plugin install tg    # Transit Gateway
```

Run `ibmcloud plugin list` and look for the five plugins.

## Step 2: Install oc, kubectl and jq

Install the OpenShift CLI, which includes `kubectl`, and `jq`. The guide uses `jq` to read IDs from JSON output.

```bash
curl -LO https://mirror.openshift.com/pub/openshift-v4/clients/ocp/stable/openshift-client-linux.tar.gz
tar -xvf openshift-client-linux.tar.gz
sudo mv oc kubectl /usr/local/bin/

# jq: on macOS run  brew install jq
#     on Linux run  sudo apt-get install -y jq
```

Run `oc version --client` to check the client.

## Step 3: Gather the information you need

Collect four values before you write the variables.

- The IBM Cloud API key, which the guide reads from `IBMCLOUD_API_KEY`.
- The target region. This guide uses `us-south`.
- The name of the resource group.
- The ID of a Transit Gateway, if the VPC connects to an existing network.

## Step 4: Write the variable block

Create a file, for example `ocp-virt-mz.env`, and paste the block. Every later chapter reads these variables. The first line stops the script if `IBMCLOUD_API_KEY` is not set.

```bash
# =============================================================================
# IBM Cloud credentials & region
# =============================================================================
IBMCLOUD_API_KEY="${IBMCLOUD_API_KEY:?Set IBMCLOUD_API_KEY environment variable}"
REGION="us-south"
RESOURCE_GROUP="ocp-virt-mz-rg"

# =============================================================================
# Naming prefix (all resources derive names from this)
# =============================================================================
NAME_PREFIX="ocp-virt-mz"

# =============================================================================
# Cluster configuration
# =============================================================================
CLUSTER_NAME="${NAME_PREFIX}-cluster"
OCP_VERSION="4.20_openshift"
BM_FLAVOR="bx2d.metal.96x384"
WORKERS_PER_ZONE=1
CNI="OVNKubernetes"  # Required for OpenShift Virtualization

# =============================================================================
# Multi-zone configuration
# =============================================================================
ZONES=(us-south-1 us-south-2 us-south-3)
declare -A SUBNET_CIDRS=(
  [us-south-1]=10.20.10.0/24
  [us-south-2]=10.20.20.0/24
  [us-south-3]=10.20.30.0/24
)

# =============================================================================
# Transit Gateway (existing TGW to connect this VPC to)
# =============================================================================
TGW_ID="your-transit-gateway-id-here"

# =============================================================================
# VPC resource names
# =============================================================================
VPC_NAME="${NAME_PREFIX}-vpc"
SG_NAME="${NAME_PREFIX}-sg"
ACL_NAME="${NAME_PREFIX}-acl"
RT_NAME="${NAME_PREFIX}-rt"

# =============================================================================
# Supporting service names
# =============================================================================
COS_NAME="${NAME_PREFIX}-cos"
KP_NAME="${NAME_PREFIX}-kp"
KP_ROOT_KEY_NAME="${NAME_PREFIX}-root-key"
SM_NAME="${NAME_PREFIX}-sm"
SM_SECRET_GROUP="${NAME_PREFIX}-secret-group"
LOGGING_NAME="${NAME_PREFIX}-logging"
MONITORING_NAME="${NAME_PREFIX}-monitoring"

# =============================================================================
# ODF configuration (matches bx2d.metal NVMe specs: 8 x 3.2TB drives)
# =============================================================================
ODF_VERSION="4.20.0"    # Match the OpenShift version; see the check below
OSD_SIZE="2980Gi"
NUM_OF_OSD="8"          # Use all 8 NVMe drives per node
OSD_STORAGE_CLASS="localblock"
AUTO_DISCOVER_DEVICES="true"
BILLING_TYPE="advanced"
RESOURCE_PROFILE="balanced"
WORKER_NODES="all"

# ODF storage features
ENABLE_NFS="true"
IGNORE_NOOBAA="true"    # NooBaa has a KMS bug on fresh installs; skip for VM workloads
DISABLE_NOOBAA_LB="true"
USE_CEPH_RBD_DEFAULT="false"
ADD_SINGLE_REPLICA_POOL="false"

# ODF encryption
CLUSTER_ENCRYPTION="true"
ENCRYPTION_IN_TRANSIT="true"

# ODF node management
TAINT_NODES="false"

# =============================================================================
# MTV configuration
# =============================================================================
MTV_CHANNEL="release-v2.11"

# =============================================================================
# Derived IDs (populated during deployment)
# =============================================================================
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
```

Table 1 explains the variables you may change.

| Variable | Value | What it sets |
|---|---|---|
| `REGION` | `us-south` | The IBM Cloud region of all resources. |
| `RESOURCE_GROUP` | `ocp-virt-mz-rg` | The resource group that holds them. |
| `NAME_PREFIX` | `ocp-virt-mz` | The start of every resource name. |
| `OCP_VERSION` | `4.20_openshift` | The OpenShift version of the cluster. |
| `BM_FLAVOR` | `bx2d.metal.96x384` | The bare metal flavor of the workers, with 8 x 3.2 TB NVMe drives. |
| `WORKERS_PER_ZONE` | `1` | The workers created in each zone. |
| `CNI` | `OVNKubernetes` | The network plug-in. OpenShift Virtualization needs it, and it cannot be changed after creation. |
| `ZONES` | three zones | The zones of the cluster. |
| `SUBNET_CIDRS` | `10.20.10.0/24`, `10.20.20.0/24`, `10.20.30.0/24` | The CIDR of the subnet in each zone. |
| `TGW_ID` | `your-transit-gateway-id-here` | The ID of the Transit Gateway that [chapter 37](37-connect-to-transit-gateway-and-set-the-default-storage-class.md) connects to. |

Table 2 explains the ODF variables. [Enable ODF with zone failure domains](35-enable-odf-with-zone-failure-domains.md) gives the add-on parameter that each one feeds.

| Variable | Value | What it sets |
|---|---|---|
| `ODF_VERSION` | `4.20.0` | The ODF add-on version. Use the version that matches the OpenShift version of the cluster. `ibmcloud ks cluster addon versions --addon openshift-data-foundation` lists the versions and the OpenShift range that each supports. |
| `OSD_SIZE` | `2980Gi` | The size of each OSD, the usable size of a 3.2 TB NVMe drive. |
| `NUM_OF_OSD` | `8` | The OSDs per node, one per NVMe drive. |
| `OSD_STORAGE_CLASS` | `localblock` | The storage class of the local NVMe PVs. |
| `AUTO_DISCOVER_DEVICES` | `true` | ODF discovers the NVMe drives of new nodes. |
| `BILLING_TYPE` | `advanced` | The ODF billing tier. |
| `RESOURCE_PROFILE` | `balanced` | The resource allocation profile. |
| `WORKER_NODES` | `all` | ODF runs on all worker nodes. |
| `ENABLE_NFS` | `true` | Creates the CephNFS storage class. |
| `IGNORE_NOOBAA` | `true` | Skips NooBaa, the object storage gateway. NooBaa can crash with a KMS error on a fresh install, and VMs do not need it. |
| `DISABLE_NOOBAA_LB` | `true` | Turns off the NooBaa load balancer. |
| `USE_CEPH_RBD_DEFAULT` | `false` | Does not make `ocs-storagecluster-ceph-rbd` the default class. |
| `ADD_SINGLE_REPLICA_POOL` | `false` | Does not create a single-replica pool. |
| `CLUSTER_ENCRYPTION` | `true` | Encrypts OSD volumes at rest through the KMS. |
| `ENCRYPTION_IN_TRANSIT` | `true` | Encrypts Ceph traffic with msgr2. |
| `TAINT_NODES` | `false` | Does not reserve nodes for ODF. |
| `MTV_CHANNEL` | `release-v2.11` | The operator channel of MTV. |

The variables under "Derived IDs" are empty here. The later chapters fill them.

Check the available ODF add-on versions after the cluster exists with `ibmcloud oc cluster addon versions --addon openshift-data-foundation`, and set `ODF_VERSION` to the latest one that supports the cluster's OpenShift version.

## Step 5: Add the helper functions

`log` prints a message with a time stamp. `wait_for_state` runs a command every `interval` seconds until its output equals `target_state`, and gives up after `max_attempts` tries. The default is 30 seconds and 360 attempts, which is three hours.

```bash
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
```

## Step 6: Sign in and target the resource group

Sign in with the API key, create the resource group if it does not exist, and target it. Every later `ibmcloud` command then works in that group and region.

```bash
ibmcloud login --apikey "$IBMCLOUD_API_KEY" -r "$REGION"

if ! ibmcloud resource group "$RESOURCE_GROUP" &>/dev/null; then
  log "Creating resource group: ${RESOURCE_GROUP}"
  ibmcloud resource group-create "$RESOURCE_GROUP"
fi

ibmcloud target -g "$RESOURCE_GROUP"

log "Logged in to region=${REGION}, resource-group=${RESOURCE_GROUP}"
```

The last line prints `Logged in to region=us-south, resource-group=ocp-virt-mz-rg`.

## Next steps

[Create the multi-zone VPC for ROKS-V](32-create-the-multi-zone-vpc.md) builds the network. To remove everything later, use [Clean up a multi-zone ROKS-V deployment](40-clean-up-a-multi-zone-roks-v-deployment.md).

## Where these come from

- [Getting started with the IBM Cloud CLI](https://cloud.ibm.com/docs/cli?topic=cli-getting-started)
- [IBM Cloud Kubernetes Service CLI reference](https://cloud.ibm.com/docs/containers?topic=containers-kubernetes-service-cli)
