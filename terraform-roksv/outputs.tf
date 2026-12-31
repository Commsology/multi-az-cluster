# =============================================================================
# Outputs — Multi-Zone OpenShift Virtualization on IBM Cloud
# =============================================================================

# -----------------------------------------------------------------------------
# Resource Group
# -----------------------------------------------------------------------------
output "resource_group_id" {
  description = "Resource group ID"
  value       = data.ibm_resource_group.rg.id
}

# -----------------------------------------------------------------------------
# VPC
# -----------------------------------------------------------------------------
output "vpc_id" {
  description = "VPC ID"
  value       = ibm_is_vpc.vpc.id
}

output "vpc_name" {
  description = "VPC name"
  value       = ibm_is_vpc.vpc.name
}

output "vpc_crn" {
  description = "VPC CRN"
  value       = ibm_is_vpc.vpc.crn
}

# -----------------------------------------------------------------------------
# Per-Zone Network
# -----------------------------------------------------------------------------
output "subnet_ids" {
  description = "Map of zone to subnet ID"
  value       = { for zone, subnet in ibm_is_subnet.subnet : zone => subnet.id }
}

output "subnet_cidrs" {
  description = "Map of zone to subnet CIDR"
  value       = { for zone, subnet in ibm_is_subnet.subnet : zone => subnet.ipv4_cidr_block }
}

output "public_gateway_ids" {
  description = "Map of zone to public gateway ID"
  value       = { for zone, pgw in ibm_is_public_gateway.pgw : zone => pgw.id }
}

# -----------------------------------------------------------------------------
# Cluster
# -----------------------------------------------------------------------------
output "cluster_id" {
  description = "OpenShift cluster ID"
  value       = ibm_container_vpc_cluster.cluster.id
}

output "cluster_name" {
  description = "OpenShift cluster name"
  value       = ibm_container_vpc_cluster.cluster.name
}

output "cluster_ingress_hostname" {
  description = "Cluster ingress hostname"
  value       = ibm_container_vpc_cluster.cluster.ingress_hostname
}

output "kubeconfig_command" {
  description = "Command to get kubeconfig"
  value       = "ibmcloud oc cluster config --cluster ${ibm_container_vpc_cluster.cluster.name} --admin"
}

# -----------------------------------------------------------------------------
# ODF Storage Classes
# -----------------------------------------------------------------------------
output "odf_storage_classes" {
  description = "ODF storage classes for VMs and workloads"
  value = {
    general        = "ocs-storagecluster-ceph-rbd"
    virtualization = "ocs-storagecluster-ceph-rbd-virtualization"
    encrypted      = "ocs-storagecluster-ceph-rbd"
    filesystem     = "ocs-storagecluster-cephfs"
    nfs            = "ocs-storagecluster-ceph-nfs"
    object         = var.ignore_noobaa ? null : "openshift-storage.noobaa.io"
  }
}

# -----------------------------------------------------------------------------
# Encryption Status
# -----------------------------------------------------------------------------
output "encryption_status" {
  description = "Encryption and storage feature configuration"
  value = {
    cluster_encryption    = var.cluster_encryption
    encryption_in_transit = var.encryption_in_transit
    nfs_enabled           = var.enable_nfs
    single_replica_pool   = var.add_single_replica_pool
    noobaa_enabled        = !var.ignore_noobaa
  }
}

# -----------------------------------------------------------------------------
# Security & Observability Services
# -----------------------------------------------------------------------------
output "key_protect_instance_id" {
  description = "Key Protect instance GUID"
  value       = ibm_resource_instance.kp.guid
}

output "secrets_manager_instance_id" {
  description = "Secrets Manager instance GUID"
  value       = ibm_resource_instance.sm.guid
}

output "logging_instance_id" {
  description = "IBM Cloud Logs instance GUID"
  value       = ibm_resource_instance.logging.guid
}

output "monitoring_instance_id" {
  description = "IBM Cloud Monitoring instance GUID"
  value       = ibm_resource_instance.monitoring.guid
}

# -----------------------------------------------------------------------------
# Transit Gateway
# -----------------------------------------------------------------------------
output "tgw_connection_id" {
  description = "Transit Gateway connection ID"
  value       = ibm_tg_connection.vpc_connection.connection_id
}

output "tgw_connection_status" {
  description = "Transit Gateway connection status"
  value       = ibm_tg_connection.vpc_connection.status
}
