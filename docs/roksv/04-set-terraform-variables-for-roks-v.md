# Set the Terraform variables for a ROKS-V deployment

Create the working folder, variables.tf and terraform.tfvars that set every input of the ROKS-V Terraform deployment: cluster, network, ODF, storage and MTV.

By the end of this tutorial you will have:

- a working folder `ocp-virt-terraform` with the file layout that the next chapters fill in;
- a `variables.tf` that declares every input, with its type, default and description;
- a `terraform.tfvars` that sets the values for a single-zone cluster in `eu-de-2`;
- an understanding of which values to verify against your worker flavor before you apply.

Nothing is created in IBM Cloud yet. The variables here describe a single-zone cluster. For a three-zone cluster, follow the multi-zone path instead. [Understand multi-zone OpenShift Virtualization on ROKS-V](30-understand-multi-zone-openshift-virtualization.md) starts the multi-zone path. [Create the ROKS-V network and services with Terraform](05-create-the-roks-v-network-and-services-with-terraform.md) uses these variables.

![The working folder ocp-virt-terraform holds variables.tf, which declares the inputs, and terraform.tfvars, which sets their values. The files main.tf and outputs.tf are written in later chapters.](images/04-set-terraform-variables-for-roks-v.drawio.svg)

[Download the editable diagram](images/04-set-terraform-variables-for-roks-v.drawio.svg) to open and edit it in draw.io. Bold labels are created in this tutorial. Grey labels are written in later chapters.

1. The working folder and its file layout (step 1).
2. `variables.tf`, with the cluster, network, dual-NIC, service, ODF and add-on inputs (steps 2 to 6).
3. `terraform.tfvars`, with the values for a single-zone cluster (step 7).

## Before you begin

- You finished [Prepare tools and sign in for ROKS-V](03-prepare-tools-and-sign-in-for-roks-v.md): Terraform 1.9.0 or later and the IBM Cloud CLI are installed.
- You have an IBM Cloud API key and the name of a resource group.
- You know the drive count and size of your worker flavor, or you plan to check them as [Understand the ROKS-V architecture](01-understand-the-roks-v-architecture.md) describes.

## Terms used in this tutorial

- **Terraform variable:** a named input that a `variable` block declares. A `terraform.tfvars` file sets its value.
- **OSD (object storage daemon):** the Ceph process that owns one NVMe drive. `osd_size` and `num_of_osd` size them.
- **Resource profile:** how much CPU and memory ODF reserves. The values are `balanced`, `lean` and `performance`.
- **msgr2:** the Ceph messenger protocol. Its secure mode is "encryption in transit".
- **NooBaa / MCG:** the Multicloud Object Gateway of ODF, for S3-compatible object storage.
- **CSI driver:** the storage driver add-on that connects a storage back end to Kubernetes. The VPC Block and VPC File CSI drivers are IBM Cloud add-ons.
- **MTV channel:** the operator update channel of the Migration Toolkit for Virtualization.
- **Localnet:** a network type that connects VMs to a physical network through an OVS bridge. The three `vni_*` variables name it.

## Step 1: Create the working folder

Create a folder named `ocp-virt-terraform` with these files. The file `main.tf` holds the providers, the VPC, the cluster, ODF and the operators. The next chapters add to it.

```text
ocp-virt-terraform/
├── main.tf
├── variables.tf
├── outputs.tf
├── terraform.tfvars
└── operators/
    ├── virtualization.tf
    └── mtv.tf
```

The chapters that follow write the operator resources into `main.tf`.

## Step 2: Declare the account, cluster and network variables

Create `variables.tf` and add these variables first. They set the API key, region, resource group, cluster, worker flavor and zone, and the names and CIDR of the VPC network. The default flavor `bx2d.metal.96x384` has 96 vCPUs, 384 GB of memory and 8 x 3.2 TB local NVMe drives. The default zone `eu-de-2` is one of the two zones, `eu-de-1` and `eu-de-2`, where bare metal is available.

```hcl
variable "ibmcloud_api_key" {
  description = "IBM Cloud API key"
  type        = string
  sensitive   = true
}

variable "kp_service_id_api_key" {
  description = "API key of a Service ID with Reader access to Key Protect, for the in-cluster secret"
  type        = string
  sensitive   = true
}

variable "region" {
  description = "IBM Cloud region"
  type        = string
  default     = "eu-de"
}

variable "resource_group" {
  description = "Resource group name"
  type        = string
}

variable "cluster_name" {
  description = "OpenShift cluster name"
  type        = string
  default     = "ocp-virt-cluster"
}

variable "ocp_version" {
  description = "OpenShift version (use 4.17 or higher for Virtualization)"
  type        = string
  default     = "4.20_openshift"  # Latest stable version
}

variable "worker_flavor" {
  description = "Bare metal worker flavor with NVMe disks"
  type        = string
  default     = "bx2d.metal.96x384"  # 96 vCPU, 384GB RAM, 8 x 3.2TB local NVMe
}

variable "workers_per_zone" {
  description = "Number of workers per zone (minimum 2 for OpenShift)"
  type        = number
  default     = 2
}

variable "zone" {
  description = "Availability zone (bare metal available in eu-de-1, eu-de-2)"
  type        = string
  default     = "eu-de-2"
}

# VPC Resource Names
variable "vpc_name" {
  description = "VPC name"
  type        = string
  default     = "ocp-virt-vpc"
}

variable "addr_prefix_name" {
  description = "Address prefix name"
  type        = string
  default     = "ocp-virt-addr-prefix"
}

variable "subnet_name" {
  description = "Subnet name"
  type        = string
  default     = "ocp-virt-subnet"
}

variable "subnet_cidr" {
  description = "Subnet CIDR block"
  type        = string
  default     = "10.240.0.0/24"
}

variable "pgw_name" {
  description = "Public gateway name"
  type        = string
  default     = "ocp-virt-pgw"
}

variable "sg_name" {
  description = "Security group name"
  type        = string
  default     = "ocp-virt-sg"
}

variable "acl_name" {
  description = "Network ACL name"
  type        = string
  default     = "ocp-virt-acl"
}

variable "rt_name" {
  description = "Routing table name"
  type        = string
  default     = "ocp-virt-rt"
}
```

## Step 3: Declare the dual-NIC variables

Add the three variables for the Localnet network. They name the VLAN tag, the physical network in the OVN bridge-mappings policy and the `ClusterUserDefinedNetwork`. [Configure dual-NIC networking for VMs](16-configure-dual-nic-networking-for-vms.md) uses them. The VLAN tag range is 1 to 500.

```hcl
# Dual-NIC / Localnet Configuration (OCP 4.20+ bare-metal feature)
variable "vni_vlan_id" {
  description = "VLAN tag for the Localnet UDN (range 1-500). Documented here for tfvars + the operators submodule that applies the NNCP/UDN manifests post-apply."
  type        = number
  default     = 250
}

variable "vni_localnet_name" {
  description = "Physical network name in the OVN bridge-mappings policy (must match the localnet field in the NNCP)"
  type        = string
  default     = "vpc-vlans"
}

variable "vni_udn_name" {
  description = "Name of the ClusterUserDefinedNetwork that exposes the Localnet to VMs"
  type        = string
  default     = "vlan250"
}
```

## Step 4: Declare the service names

Add the variables that name the Cloud Object Storage, Key Protect, Secrets Manager, IBM Cloud Logs and IBM Cloud Monitoring instances. All defaults start with the prefix `ocp-virt-`.

```hcl
variable "cos_name" {
  description = "Cloud Object Storage instance name"
  type        = string
  default     = "ocp-virt-cos"
}

# Key Protect Configuration
variable "kp_name" {
  description = "Key Protect instance name"
  type        = string
  default     = "ocp-virt-kp"
}

variable "kp_root_key_name" {
  description = "Key Protect root key name"
  type        = string
  default     = "ocp-virt-root-key"
}

# Secrets Manager Configuration
variable "sm_name" {
  description = "Secrets Manager instance name"
  type        = string
  default     = "ocp-virt-sm"
}

variable "sm_secret_group" {
  description = "Secrets Manager secret group name"
  type        = string
  default     = "ocp-virt-secret-group"
}

# Logging Configuration
variable "logging_name" {
  description = "IBM Cloud Logs instance name"
  type        = string
  default     = "ocp-virt-logging"
}

# Monitoring Configuration
variable "monitoring_name" {
  description = "IBM Cloud Monitoring instance name"
  type        = string
  default     = "ocp-virt-monitoring"
}
```

## Step 5: Declare the ODF variables

Add the ODF inputs: the add-on version, the OSD size and count, and the storage, encryption and node options. Match `odf_version` to the OCP version. Set `osd_size` to the PV size that `oc get pv | grep localblock` shows once the cluster is up. A 3.2 TB drive provisions as about 2980 GiB. Set `num_of_osd` from 1 up to the drive count of the flavor. [Choose an ODF storage class for VMs](../common/choose-an-odf-storage-class-for-vms.md) explains how the two give usable capacity.

```hcl
# ODF Configuration
variable "odf_version" {
  description = "ODF addon version"
  type        = string
  default     = "4.20.0"  # Match with OCP version
}

variable "osd_size" {
  description = "OSD size - usable size of NVMe drive (verify per-flavor with `oc get pv | grep localblock` after the cluster is up)"
  type        = string
  default     = "2980Gi"  # 3.2TB NVMe = ~2980GiB usable (binary conversion)
}

variable "num_of_osd" {
  description = "Number of OSDs per node (start with 1, max = NVMe drive count for the chosen bare-metal flavor)"
  type        = string
  default     = "1"  # Start with 1, scale as needed (max 8 per node)
}

variable "enable_nfs" {
  description = "Enable NFS storage class for legacy applications"
  type        = bool
  default     = true
}

variable "encryption_in_transit" {
  description = "Enable encryption in transit (msgr2 secure mode)"
  type        = bool
  default     = true
}

variable "cluster_encryption" {
  description = "Enable cluster encryption (OSD volumes encrypted at rest)"
  type        = bool
  default     = true
}

variable "add_single_replica_pool" {
  description = "Add a single replica pool (no redundancy - for scratch/ephemeral data only)"
  type        = bool
  default     = false
}

variable "ignore_noobaa" {
  description = "Set to true to skip NooBaa/MCG deployment"
  type        = bool
  default     = false  # keep object storage
}

variable "resource_profile" {
  description = "ODF resource profile: balanced, lean, or performance"
  type        = string
  default     = "balanced"
}

variable "use_ceph_rbd_as_default" {
  description = "Set ocs-storagecluster-ceph-rbd as default storage class"
  type        = bool
  default     = false
}

variable "taint_nodes" {
  description = "Taint worker nodes for ODF-only workloads"
  type        = bool
  default     = false
}

variable "disable_noobaa_lb" {
  description = "Disable NooBaa load balancer (use internal only)"
  type        = bool
  default     = false
}
```

## Step 6: Declare the storage add-on and MTV variables

Add the variables for the VPC Block and VPC File CSI drivers and for the MTV operator channel. The deployment disables the VPC Block CSI driver, because ODF local storage replaces it.

```hcl
# Storage Addon Configuration
variable "disable_vpc_block_csi" {
  description = "Disable VPC Block CSI Driver (recommended when using ODF)"
  type        = bool
  default     = true
}

variable "enable_vpc_file_csi" {
  description = "Enable VPC File CSI Driver for IBM Cloud File Storage"
  type        = bool
  default     = false
}

variable "vpc_file_csi_version" {
  description = "VPC File CSI Driver version"
  type        = string
  default     = "2.0"
}

# MTV Configuration
variable "mtv_channel" {
  description = "MTV operator channel"
  type        = string
  default     = "release-v2.11"
}
```

## Step 7: Create terraform.tfvars

Create `terraform.tfvars` with the values for a single-zone cluster in `eu-de-2`. Replace `your-api-key-here`, `your-service-id-api-key-here` and `your-resource-group`. The second key belongs to a Service ID with Reader access to the Key Protect instance. The secret that holds it can be read inside the cluster, so it must not be your account API key. The file holds both keys, so keep it out of version control.

```hcl
ibmcloud_api_key = "your-api-key-here"
kp_service_id_api_key = "your-service-id-api-key-here"
region           = "eu-de"
resource_group   = "your-resource-group"

# -----------------------------------------------------------------------------
# Naming Convention
# -----------------------------------------------------------------------------
cluster_name     = "ocp-virt-cluster"
vpc_name         = "ocp-virt-vpc"
addr_prefix_name = "ocp-virt-addr-prefix"
subnet_name      = "ocp-virt-subnet"
pgw_name         = "ocp-virt-pgw"
sg_name          = "ocp-virt-sg"
acl_name         = "ocp-virt-acl"
rt_name          = "ocp-virt-rt"
cos_name         = "ocp-virt-cos"

# -----------------------------------------------------------------------------
# Security & Encryption
# -----------------------------------------------------------------------------
kp_name          = "ocp-virt-kp"
kp_root_key_name = "ocp-virt-root-key"
sm_name          = "ocp-virt-sm"
sm_secret_group  = "ocp-virt-secret-group"

# -----------------------------------------------------------------------------
# Observability
# -----------------------------------------------------------------------------
logging_name     = "ocp-virt-logging"
monitoring_name  = "ocp-virt-monitoring"

# -----------------------------------------------------------------------------
# Network Configuration
# -----------------------------------------------------------------------------
zone             = "eu-de-2"         # Single zone (bare metal available)
subnet_cidr      = "10.240.0.0/24"    # Explicit CIDR block

# -----------------------------------------------------------------------------
# Dual-NIC / Localnet Configuration (OCP 4.20+)
# -----------------------------------------------------------------------------
vni_vlan_id       = 250               # Range 1-500
vni_localnet_name = "vpc-vlans"
vni_udn_name      = "vlan250"

# -----------------------------------------------------------------------------
# Cluster Configuration
# -----------------------------------------------------------------------------
ocp_version      = "4.20_openshift"
worker_flavor    = "bx2d.metal.96x384"
workers_per_zone = 2                  # Minimum 2 for OpenShift

# -----------------------------------------------------------------------------
# ODF Configuration (NVMe specs vary by flavor — verify after cluster is up)
# -----------------------------------------------------------------------------
odf_version             = "4.20.0"
osd_size                = "2980Gi"      # Usable size of 3.2TB NVMe (binary conversion)
num_of_osd              = "1"           # Start with 1 OSD per node (can scale to 8)
resource_profile        = "balanced"    # balanced, lean, or performance

# Storage Features
enable_nfs              = true          # Enable NFS storage class
ignore_noobaa           = false         # false = deploy NooBaa/MCG for object storage
disable_noobaa_lb       = false         # false = enable external NooBaa LB
use_ceph_rbd_as_default = false         # Set Ceph RBD as default storage class
add_single_replica_pool = false         # Add single-replica pool (no redundancy, scratch data only)

# Encryption
cluster_encryption      = true          # Encrypt OSD volumes at rest (requires KMS)
encryption_in_transit   = true          # Encrypt all network traffic (msgr2)

# Node Management
taint_nodes             = false         # Taint nodes for ODF-only workloads

# -----------------------------------------------------------------------------
# Storage Addon Configuration
# -----------------------------------------------------------------------------
disable_vpc_block_csi   = true          # Disable VPC Block CSI (not needed with ODF local storage)
enable_vpc_file_csi     = false         # Enable VPC File CSI if needed
vpc_file_csi_version    = "2.0"         # VPC File CSI Driver version

# -----------------------------------------------------------------------------
# MTV Configuration
# -----------------------------------------------------------------------------
mtv_channel      = "release-v2.11"
```

Check each ODF value against the cluster once it is up, because the NVMe specifications vary by flavor.

## Next steps

Continue with [Create the ROKS-V network and services with Terraform](05-create-the-roks-v-network-and-services-with-terraform.md).

## Where these come from

- [IBM Cloud OpenShift version information](https://cloud.ibm.com/docs/openshift?topic=openshift-openshift_versions)
- [Terraform IBM provider: ibm_container_addons](https://registry.terraform.io/providers/IBM-Cloud/ibm/latest/docs/resources/container_addons)
- [IBM Cloud ODF deployment](https://cloud.ibm.com/docs/openshift?topic=openshift-deploy-odf-vpc)
