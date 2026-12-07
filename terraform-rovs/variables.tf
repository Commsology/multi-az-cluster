# =============================================================================
# Variables — Multi-Zone ROVS VPC Layer
# =============================================================================

# -----------------------------------------------------------------------------
# IBM Cloud Credentials & Region
# -----------------------------------------------------------------------------
variable "ibmcloud_api_key" {
  description = "IBM Cloud API key. Supply via: export TF_VAR_ibmcloud_api_key=..."
  type        = string
  sensitive   = true
}

variable "region" {
  description = "IBM Cloud region. ROVS is available in us-south, us-east, ca-tor, ca-mon, eu-de."
  type        = string
  default     = "us-south"
}

# -----------------------------------------------------------------------------
# Naming & Resource Group
# -----------------------------------------------------------------------------
variable "name_prefix" {
  description = "Prefix applied to all resource names"
  type        = string
  default     = "rovs"
}

variable "resource_group_name" {
  description = "Existing IBM Cloud resource group name"
  type        = string
  default     = "rovs-rg"
}

# -----------------------------------------------------------------------------
# Multi-Zone Network
# -----------------------------------------------------------------------------
variable "subnet_cidrs" {
  description = "Map of zone name to subnet CIDR. Keys define the zone set; must include at least 3 zones for production."
  type        = map(string)
  default = {
    "us-south-1" = "10.10.10.0/24"
    "us-south-2" = "10.10.20.0/24"
    "us-south-3" = "10.10.30.0/24"
  }

  validation {
    condition     = length(var.subnet_cidrs) >= 3
    error_message = "Provide at least 3 zones (subnet_cidrs entries) for a production Virtualization Service cluster."
  }
}

# -----------------------------------------------------------------------------
# OpenShift Cluster (console-created — values used as reference for the
# console wizard and captured here for documentation consistency)
# -----------------------------------------------------------------------------
variable "ocp_version" {
  description = "OpenShift version to select in the console (4.21+ recommended for ROVS)"
  type        = string
  default     = "4.21"
}

variable "worker_flavor" {
  description = "Worker node flavor. ROVS requires openshift-vs-compatible profiles (e.g. bx2d.metal.96x384 or bx3d.metal.48x256)."
  type        = string
  default     = "bx2d.metal.96x384"
}

variable "workers_per_zone" {
  description = "Number of worker nodes per zone"
  type        = number
  default     = 3
}
