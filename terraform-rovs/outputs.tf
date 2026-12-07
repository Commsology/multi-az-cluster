# =============================================================================
# Outputs — Multi-Zone ROVS VPC Layer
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

output "public_gateway_ids" {
  description = "Map of zone to public gateway ID"
  value       = { for zone, pgw in ibm_is_public_gateway.pgw : zone => pgw.id }
}

# -----------------------------------------------------------------------------
# Next Step — Cluster Creation
# -----------------------------------------------------------------------------
output "next_step" {
  description = "Instructions for creating the ROVS cluster in the IBM Cloud console"
  value       = <<-EOT
    VPC layer is ready. To create the ROVS cluster:

    1. In the IBM Cloud console (https://cloud.ibm.com), go to Infrastructure > OpenShift Virtualization > Create cluster
    2. Select region: ${var.region}
    3. Select resource group: ${var.resource_group_name}
    4. Select VPC: ${var.name_prefix}-vpc  (VPC ID: use `terraform output vpc_id`)
    5. Add one worker pool per zone using subnets:
       ${join("\n       ", [for z, cidr in var.subnet_cidrs : "${z} → ${var.name_prefix}-subnet-${z} (${cidr})"])}
    6. Set worker flavor: ${var.worker_flavor}
    7. Set workers per zone: ${var.workers_per_zone}
    8. Set OpenShift version: ${var.ocp_version}
    9. The "openshift-virtualization" add-on is always-on and will be enabled automatically.
    10. After the cluster is ready, run:
          ibmcloud ks cluster config --cluster <cluster-name> --admin
  EOT
}
