# =============================================================================
# Variables — Multi-Zone OpenShift Virtualization on IBM Cloud
# =============================================================================

# -----------------------------------------------------------------------------
# IBM Cloud Credentials & Region
# -----------------------------------------------------------------------------
variable "ibmcloud_api_key" {
  description = "IBM Cloud API key"
  type        = string
  sensitive   = true
}

variable "region" {
  description = "IBM Cloud region (us-south has bx2d-metal-96x384 in all 3 zones)"
  type        = string
  default     = "us-south"
}

variable "kp_service_id_api_key" {
  description = "API key of a dedicated Service ID with Reader-only access to the Key Protect instance, used for the in-cluster ibm-kp-secret. Required: the secret is visible inside the cluster, so it must not be the account API key."
  type        = string
  sensitive   = true

  validation {
    condition     = trimspace(var.kp_service_id_api_key) != ""
    error_message = "kp_service_id_api_key must not be empty. Create a Service ID with Reader-only access to the Key Protect instance and set TF_VAR_kp_service_id_api_key."
  }

  validation {
    condition     = var.kp_service_id_api_key != var.ibmcloud_api_key
    error_message = "kp_service_id_api_key must differ from ibmcloud_api_key. The cluster-visible secret must not hold the deploy key."
  }
}

# -----------------------------------------------------------------------------
# Cluster network exposure (security tradeoffs — defaults preserve the simple
# public-egress deploy; override to harden)
# -----------------------------------------------------------------------------
variable "disable_public_service_endpoint" {
  description = "Disable the public service endpoint (private-only master access). Default false keeps the public endpoint; set true to harden (requires private connectivity such as VPN or Transit Gateway)."
  type        = bool
  default     = false
}

variable "disable_outbound_traffic_protection" {
  description = "Disable outbound traffic protection so workers can reach the public internet for image pulls and updates. Default true preserves the guide's simple public-egress deploy; set false to harden (requires egress via a VPE or explicit allowlist)."
  type        = bool
  default     = true
}

# -----------------------------------------------------------------------------
# Naming & Resource Group
# -----------------------------------------------------------------------------
variable "name_prefix" {
  description = "Prefix for all resource names"
  type        = string
  default     = "ocp-virt-mz"
}

variable "resource_group_name" {
  description = "Resource group name (will be created)"
  type        = string
  default     = "ocp-virt-mz-rg"
}

# -----------------------------------------------------------------------------
# Multi-Zone Network
# -----------------------------------------------------------------------------
variable "zones" {
  description = "Availability zones for the cluster"
  type        = list(string)
  default     = ["us-south-1", "us-south-2", "us-south-3"]
}

variable "subnet_cidrs" {
  description = "Map of zone name to subnet CIDR (must not conflict with existing VPCs on TGW)"
  type        = map(string)
  default = {
    "us-south-1" = "10.20.10.0/24"
    "us-south-2" = "10.20.20.0/24"
    "us-south-3" = "10.20.30.0/24"
  }
}

# -----------------------------------------------------------------------------
# Transit Gateway
# -----------------------------------------------------------------------------
variable "tgw_id" {
  description = "Existing Transit Gateway ID to connect the VPC"
  type        = string
}

# -----------------------------------------------------------------------------
# OpenShift Cluster
# -----------------------------------------------------------------------------
variable "ocp_version" {
  description = "OpenShift version (4.17+ required for Virtualization)"
  type        = string
  default     = "4.20_openshift"
}

variable "worker_flavor" {
  description = "Bare metal worker flavor with NVMe disks"
  type        = string
  default     = "bx2d.metal.96x384"
}

variable "workers_per_zone" {
  description = "Number of bare metal workers per zone"
  type        = number
  default     = 1
}

# OVN-Kubernetes is the default CNI for OpenShift 4.12+ on IBM Cloud
# No variable needed — it cannot be changed

# -----------------------------------------------------------------------------
# ODF Configuration
# -----------------------------------------------------------------------------
variable "odf_version" {
  description = "ODF addon version (must match OCP major.minor)"
  type        = string
  default     = "4.20.0"
}

variable "osd_size" {
  description = "OSD size — usable size of NVMe drive (2980Gi for 3.2TB bx2d-metal drives)"
  type        = string
  default     = "2980Gi"
}

variable "num_of_osd" {
  description = "Number of OSDs per node (1–8 for bx2d-metal with 8 NVMe drives)"
  type        = string
  default     = "1"
}

variable "resource_profile" {
  description = "ODF resource profile: balanced, lean, or performance"
  type        = string
  default     = "balanced"
}

variable "enable_nfs" {
  description = "Enable NFS storage class for legacy applications"
  type        = bool
  default     = true
}

variable "use_ceph_rbd_as_default" {
  description = "Set ocs-storagecluster-ceph-rbd as default storage class"
  type        = bool
  default     = false
}

variable "ignore_noobaa" {
  description = "Set to true to skip NooBaa/MCG deployment"
  type        = bool
  default     = false
}

variable "disable_noobaa_lb" {
  description = "Disable NooBaa load balancer (use internal only)"
  type        = bool
  default     = false
}

variable "add_single_replica_pool" {
  description = "Add single-replica pool (no redundancy — scratch/ephemeral data only)"
  type        = bool
  default     = false
}

variable "cluster_encryption" {
  description = "Enable cluster encryption (OSD volumes encrypted at rest via KMS)"
  type        = bool
  default     = true
}

variable "encryption_in_transit" {
  description = "Enable encryption in transit (Ceph msgr2 secure mode)"
  type        = bool
  default     = true
}

variable "taint_nodes" {
  description = "Taint worker nodes for ODF-only workloads"
  type        = bool
  default     = false
}

# -----------------------------------------------------------------------------
# MTV Configuration
# -----------------------------------------------------------------------------
variable "mtv_channel" {
  description = "MTV operator subscription channel"
  type        = string
  default     = "release-v2.7"
}
