# Prepare the environment file for a ROKS-V cluster

Create the file ocp-virt.env that holds every name, size and ODF setting for a self-managed OpenShift Virtualization cluster on IBM Cloud, then log in with it.

By the end of this tutorial you will have:

- a file named `ocp-virt.env` with one variable for each name, size and setting used in chapters 11 to 20;
- the file loaded into your shell and kept out of source control;
- an IBM Cloud CLI session logged in to your region and resource group;
- the shell function `update_env`, which writes IDs back into the file as later chapters create resources.

This chapter creates nothing in IBM Cloud. [Create the VPC for ROKS-V](11-create-the-roks-v-vpc.md) is the next chapter.

![The file ocp-virt.env is loaded into your shell with source. It is listed in .gitignore. The IBM Cloud CLI logs in to the region eu-de with it, and the function update_env writes IDs back to the file.](images/10-prepare-the-roks-v-environment.drawio.svg)

[Download the editable diagram](images/10-prepare-the-roks-v-environment.drawio.svg) to open and edit it in draw.io. Bold labels are created in this tutorial. The grey label is your IBM Cloud account.

1. The environment file (step 1).
2. The variables that `source` loads into your shell (step 2).
3. The `.gitignore` entry that keeps the file out of source control (step 3).
4. The logged-in IBM Cloud session (step 4).
5. The `update_env` function (step 5).

## Before you begin

- The IBM Cloud CLI (`ibmcloud`) is installed, with its `is` (VPC), `oc` (OpenShift), `kp` (Key Protect) and `secrets-manager` plug-ins. [Prepare tools and sign in to IBM Cloud for ROKS-V](03-prepare-tools-and-sign-in-for-roks-v.md) lists the tools and installs the first two plug-ins. [Step 1 of the multi-zone tools chapter](31-prepare-the-tools-and-variables-for-a-multi-zone-cluster.md) has the commands for `kp` and `secrets-manager`.
- `jq` is installed. Later chapters use it to read IDs from JSON output.
- You have an IBM Cloud API key and the name of a resource group that you can create resources in.

## Terms used in this tutorial

- **ROKS-V:** the self-managed path. You install and run ODF, OpenShift Virtualization, MTV and NMState on a standard Red Hat OpenShift on IBM Cloud (ROKS) cluster.
- **Resource group:** an IBM Cloud container that holds resources and controls who can use them.
- **Name prefix:** the text `ocp-virt`, put at the start of every resource name so that the resources of this deployment are easy to find.
- **Bare metal flavor:** the machine type of a worker node. A bare metal flavor has no hypervisor between the operating system and the hardware.
- **CNI:** the container network interface, the plug-in that provides pod networking. OVN-Kubernetes is the CNI that OpenShift Virtualization needs.
- **ODF:** OpenShift Data Foundation, the storage layer, built on Ceph.
- **OSD:** an object storage daemon, the Ceph process that manages one storage device. One OSD uses one NVMe drive.
- **Key Protect:** the IBM Cloud service that holds the root key used to encrypt cluster data.
- **Localnet network:** a secondary VM network that connects a VM to a VLAN on the worker's second network card (`eth1`).
- **OVS bridge:** a virtual switch (Open vSwitch) on a worker node.
- **NNCP:** a NodeNetworkConfigurationPolicy, the resource that NMState uses to set up network devices on workers.

## Step 1: Create the environment file

Write all settings to one file. Keeping them in one place separates secrets from commands and lets you repeat the deployment. Replace `your-api-key-here` and `your-resource-group` with your own values. The section "What the variables set" explains every variable.

```bash
cat << 'EOF' > ocp-virt.env
# =============================================================================
# OpenShift Virtualization on IBM Cloud - Environment Configuration
# =============================================================================

# -----------------------------------------------------------------------------
# IBM Cloud Configuration
# -----------------------------------------------------------------------------
export IBMCLOUD_API_KEY="your-api-key-here"
export REGION="eu-de"
export RESOURCE_GROUP="your-resource-group"

# -----------------------------------------------------------------------------
# Naming Convention (all resources will use this prefix)
# -----------------------------------------------------------------------------
export NAME_PREFIX="ocp-virt"

# -----------------------------------------------------------------------------
# Cluster Configuration
# -----------------------------------------------------------------------------
export CLUSTER_NAME="${NAME_PREFIX}-cluster"
export OCP_VERSION="4.20_openshift"
export BM_FLAVOR="bx2d.metal.96x384"
export WORKERS_PER_ZONE=2
export CNI="OVNKubernetes"            # Required for OpenShift Virtualization

# Zone (bare metal available in eu-de-1, eu-de-2 for Frankfurt)
export ZONE="eu-de-2"

# -----------------------------------------------------------------------------
# VPC Configuration
# -----------------------------------------------------------------------------
export VPC_NAME="${NAME_PREFIX}-vpc"
export ADDR_PREFIX_NAME="${NAME_PREFIX}-addr-prefix"
export SUBNET_NAME="${NAME_PREFIX}-subnet"
export SUBNET_CIDR="10.240.0.0/24"    # /24 = 256 addresses
export PGW_NAME="${NAME_PREFIX}-pgw"
export SG_NAME="${NAME_PREFIX}-sg"
export ACL_NAME="${NAME_PREFIX}-acl"
export RT_NAME="${NAME_PREFIX}-rt"

# -----------------------------------------------------------------------------
# Dual-NIC / Localnet Configuration (OCP 4.20+ bare-metal feature)
#
# eth1 is provisioned automatically on every bare-metal worker — no separate
# VNI subnet, no `ibmcloud is virtual-network-interface-create`. The chapters put
# eth1 into an OVS bridge and expose it to VMs as a Localnet UDN.
# -----------------------------------------------------------------------------
export VNI_VLAN_ID="250"                    # VLAN tag for the Localnet UDN (range 1-500)
export VNI_LOCALNET_NAME="vpc-vlans"        # Physical network name (must match NNCP bridge-mapping)
export VNI_UDN_NAME="vlan250"               # ClusterUserDefinedNetwork name
export VNI_BRIDGE_NAME="br-eth1"            # OVS bridge name on workers

# -----------------------------------------------------------------------------
# ODF Configuration (NVMe specs vary by flavor — verify after cluster is up)
# -----------------------------------------------------------------------------
export ODF_VERSION="4.20.0"
export OSD_SIZE="2980Gi"              # Usable size of 3.2TB NVMe (binary: 3.2TB = ~2980GiB)
export NUM_OF_OSD="1"                 # OSDs per node (1-8, start with 1)
export OSD_STORAGE_CLASS="localblock"
export AUTO_DISCOVER_DEVICES="true"
export BILLING_TYPE="advanced"
export RESOURCE_PROFILE="balanced"    # balanced, lean, or performance
export WORKER_NODES="all"             # all or specific worker nodes

# ODF Storage Features
export ENABLE_NFS="true"              # Enable NFS storage class
export IGNORE_NOOBAA="false"          # false = deploy object storage (NooBaa/MCG)
export DISABLE_NOOBAA_LB="false"      # false = enable external NooBaa LB
export USE_CEPH_RBD_DEFAULT="false"   # Set Ceph RBD as default storage class
export ADD_SINGLE_REPLICA_POOL="false" # Add single-replica pool (no redundancy, for scratch/ephemeral data)

# ODF Encryption
export CLUSTER_ENCRYPTION="true"      # Encrypt OSD volumes at rest
export ENCRYPTION_IN_TRANSIT="true"   # Encrypt all network traffic (msgr2)

# ODF Node Management
export TAINT_NODES="false"            # Taint nodes for ODF-only workloads

# -----------------------------------------------------------------------------
# MTV Configuration
# -----------------------------------------------------------------------------
export MTV_CHANNEL="release-v2.11"

# -----------------------------------------------------------------------------
# COS Configuration
# -----------------------------------------------------------------------------
export COS_NAME="${NAME_PREFIX}-cos"

# -----------------------------------------------------------------------------
# Key Protect Configuration (for cluster encryption)
# -----------------------------------------------------------------------------
export KP_NAME="${NAME_PREFIX}-kp"
export KP_ROOT_KEY_NAME="${NAME_PREFIX}-root-key"

# -----------------------------------------------------------------------------
# Secrets Manager Configuration
# -----------------------------------------------------------------------------
export SM_NAME="${NAME_PREFIX}-sm"
export SM_SECRET_GROUP="${NAME_PREFIX}-secret-group"

# -----------------------------------------------------------------------------
# Logging Configuration (IBM Cloud Logs)
# -----------------------------------------------------------------------------
export LOGGING_NAME="${NAME_PREFIX}-logging"

# -----------------------------------------------------------------------------
# Monitoring Configuration (IBM Cloud Monitoring)
# -----------------------------------------------------------------------------
export MONITORING_NAME="${NAME_PREFIX}-monitoring"

# -----------------------------------------------------------------------------
# Derived Variables (populated during deployment)
# -----------------------------------------------------------------------------
export VPC_ID=""
export SUBNET_ID=""
export PGW_ID=""
export SG_ID=""
export ACL_ID=""
export RT_ID=""
export COS_CRN=""
export KP_CRN=""
export KP_INSTANCE_ID=""
export KP_ROOT_KEY_ID=""
export SM_CRN=""
export SM_INSTANCE_ID=""
export SM_SECRET_GROUP_ID=""
export LOGGING_INSTANCE_ID=""
export MONITORING_INSTANCE_ID=""
EOF
```

## What the variables set

The file holds these variables.

| Variable | Value in the file | What it sets |
|---|---|---|
| `IBMCLOUD_API_KEY` | your key | The API key that `ibmcloud login` uses. Do not use it for the Key Protect secret of chapter 13, which needs a separate Service ID key in `KP_SERVICE_API_KEY`. |
| `REGION` | `eu-de` | The IBM Cloud region (Frankfurt). |
| `RESOURCE_GROUP` | your group | The resource group that new resources go into. |
| `NAME_PREFIX` | `ocp-virt` | The start of every resource name. |
| `CLUSTER_NAME` | `${NAME_PREFIX}-cluster` | The cluster name. |
| `OCP_VERSION` | `4.20_openshift` | The OpenShift version. Dual-NIC networking needs 4.20 or later. |
| `BM_FLAVOR` | `bx2d.metal.96x384` | The bare metal flavor of the workers. |
| `WORKERS_PER_ZONE` | `2` | The number of workers in each zone. |
| `CNI` | `OVNKubernetes` | The pod network plug-in, which OpenShift Virtualization requires. |
| `ZONE` | `eu-de-2` | The zone for the single-zone cluster. Bare metal is available in `eu-de-1` and `eu-de-2` in Frankfurt. |

These variables name the VPC resources.

| Variable | Value in the file | What it sets |
|---|---|---|
| `VPC_NAME` | `${NAME_PREFIX}-vpc` | The VPC name. |
| `ADDR_PREFIX_NAME` | `${NAME_PREFIX}-addr-prefix` | The address prefix name. |
| `SUBNET_NAME` | `${NAME_PREFIX}-subnet` | The subnet name. |
| `SUBNET_CIDR` | `10.240.0.0/24` | The subnet range. A /24 holds 256 addresses. |
| `PGW_NAME` | `${NAME_PREFIX}-pgw` | The public gateway name. |
| `SG_NAME`, `ACL_NAME`, `RT_NAME` | `${NAME_PREFIX}-sg`, `-acl`, `-rt` | The new names for the VPC's default security group, network ACL and routing table. |

These variables control the second network card and the VM network. `eth1` is provisioned automatically on every bare metal worker with OpenShift 4.20 and later. No separate VNI subnet and no `ibmcloud is virtual-network-interface-create` call are needed. Chapter 16 puts `eth1` into an OVS bridge and exposes it to VMs as a localnet network.

| Variable | Value in the file | What it sets |
|---|---|---|
| `VNI_VLAN_ID` | `250` | The VLAN tag for the localnet network. The range is 1 to 500. |
| `VNI_LOCALNET_NAME` | `vpc-vlans` | The physical network name. It must match the bridge mapping in the NNCP. |
| `VNI_UDN_NAME` | `vlan250` | The name of the `ClusterUserDefinedNetwork`. |
| `VNI_BRIDGE_NAME` | `br-eth1` | The OVS bridge name on the workers. |

These variables set up ODF. Flavors differ in NVMe drive sizes, so check the values after the cluster is up.

| Variable | Value in the file | What it sets |
|---|---|---|
| `ODF_VERSION` | `4.20.0` | The ODF add-on version. |
| `OSD_SIZE` | `2980Gi` | The usable size of one 3.2 TB NVMe drive. 3.2 TB in decimal units is about 2980 GiB in binary units. |
| `NUM_OF_OSD` | `1` | The OSDs per node, from 1 to 8. Start with 1. |
| `OSD_STORAGE_CLASS` | `localblock` | The storage class that holds the local NVMe devices. |
| `AUTO_DISCOVER_DEVICES` | `true` | Whether ODF finds the drives of new nodes by itself. |
| `BILLING_TYPE` | `advanced` | The ODF billing type. |
| `RESOURCE_PROFILE` | `balanced` | The resource profile: `balanced`, `lean` or `performance`. |
| `WORKER_NODES` | `all` | The nodes ODF uses: `all` or specific worker nodes. |
| `ENABLE_NFS` | `true` | Creates the NFS storage class. |
| `IGNORE_NOOBAA` | `false` | `false` deploys object storage (NooBaa, also called MCG). |
| `DISABLE_NOOBAA_LB` | `false` | `false` enables the external NooBaa load balancer. |
| `USE_CEPH_RBD_DEFAULT` | `false` | Whether Ceph RBD becomes the default storage class. |
| `ADD_SINGLE_REPLICA_POOL` | `false` | Adds a single-replica pool. It has no redundancy and suits scratch or ephemeral data. |
| `CLUSTER_ENCRYPTION` | `true` | Encrypts OSD volumes at rest. |
| `ENCRYPTION_IN_TRANSIT` | `true` | Encrypts all storage network traffic (msgr2). |
| `TAINT_NODES` | `false` | Whether to taint nodes so that only ODF workloads run on them. |

These variables name the supporting services and the MTV channel.

| Variable | Value in the file | What it sets |
|---|---|---|
| `MTV_CHANNEL` | `release-v2.11` | The operator channel for the Migration Toolkit for Virtualization. |
| `COS_NAME` | `${NAME_PREFIX}-cos` | The Object Storage instance, which the OpenShift registry needs. |
| `KP_NAME`, `KP_ROOT_KEY_NAME` | `${NAME_PREFIX}-kp`, `${NAME_PREFIX}-root-key` | The Key Protect instance and its root key. |
| `SM_NAME`, `SM_SECRET_GROUP` | `${NAME_PREFIX}-sm`, `${NAME_PREFIX}-secret-group` | The Secrets Manager instance and its secret group. |
| `LOGGING_NAME` | `${NAME_PREFIX}-logging` | The IBM Cloud Logs instance. |
| `MONITORING_NAME` | `${NAME_PREFIX}-monitoring` | The IBM Cloud Monitoring instance. |

The derived variables (`VPC_ID`, `SUBNET_ID`, `PGW_ID`, `SG_ID`, `ACL_ID`, `RT_ID`, `COS_CRN`, `KP_CRN`, `KP_INSTANCE_ID`, `KP_ROOT_KEY_ID`, `SM_CRN`, `SM_INSTANCE_ID`, `SM_SECRET_GROUP_ID`, `LOGGING_INSTANCE_ID`, `MONITORING_INSTANCE_ID`) start empty. Chapter 11 fills them as it creates each resource.

## Step 2: Load the file into your shell

Run `source` before any command in the next chapters. The command reads the file and sets every variable in the current shell. The `echo` line confirms that the values loaded.

```bash
source ocp-virt.env

echo "Cluster: $CLUSTER_NAME | Region: $REGION | Flavor: $BM_FLAVOR"
```

The line prints the cluster name `ocp-virt-cluster`, the region `eu-de` and the flavor `bx2d.metal.96x384`, unless you changed them.

## Step 3: Keep the file out of source control

The file holds your API key. Add it to `.gitignore` so that it is not committed.

```bash
echo "ocp-virt.env" >> .gitignore
```

## Step 4: Log in to IBM Cloud

Log in with the API key, to the region and resource group from the file. `-r` sets the region and `-g` sets the resource group.

```bash
ibmcloud login --apikey $IBMCLOUD_API_KEY -r $REGION -g $RESOURCE_GROUP
```

The CLI prints the account, region and resource group of the session. Check that the resource group is the one you chose.

## Step 5: Define the helper that writes IDs back to the file

Later commands save each new resource ID into `ocp-virt.env` so that a later `source` restores it. The function `update_env` does the edit. It uses `sed -i ''` on macOS and `sed -i` on Linux, because the two systems take different arguments.

```bash
update_env() {
  local key=$1
  local value=$2
  if [[ "$OSTYPE" == "darwin"* ]]; then
    sed -i '' "s|^export ${key}=.*|export ${key}=\"${value}\"|" ocp-virt.env
  else
    sed -i "s|^export ${key}=.*|export ${key}=\"${value}\"|" ocp-virt.env
  fi
}
```

A shell function lasts only as long as the shell. Define it again in each new terminal before you run chapter 11.

## Next steps

Go on to [Create the VPC for ROKS-V](11-create-the-roks-v-vpc.md). To remove everything later, use [Delete a ROKS-V deployment and its IBM Cloud resources](20-clean-up-a-roks-v-deployment.md).

## Where these come from

- [Getting started with the IBM Cloud CLI](https://cloud.ibm.com/docs/cli?topic=cli-getting-started)
- [IBM Cloud Kubernetes Service CLI reference](https://cloud.ibm.com/docs/containers?topic=containers-kubernetes-service-cli)
