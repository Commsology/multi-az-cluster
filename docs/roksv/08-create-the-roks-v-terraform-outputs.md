# Create the Terraform outputs for a ROKS-V deployment

Write `outputs.tf` so that Terraform prints the VPC, cluster, storage class, encryption and service instance details of the ROKS-V deployment after the apply.

By the end of this tutorial you will have an `outputs.tf` with these outputs:

- VPC and subnet: `vpc_id`, `vpc_name`, `subnet_id`, `subnet_cidr`, plus the dual-NIC values `vni_vlan_id` and `vni_udn_name`;
- cluster: `cluster_id`, `cluster_name`, `cluster_ingress_hostname` and `kubeconfig_command`;
- storage and encryption: `odf_storage_classes` and `encryption_status`;
- services: `key_protect_instance_id`, `secrets_manager_instance_id`, `logging_instance_id` and `monitoring_instance_id`.

This tutorial writes a file and creates nothing in IBM Cloud. [Run the ROKS-V Terraform deployment](09-run-the-roks-v-terraform-deployment.md) uses the output `kubeconfig_command`.

![The file outputs.tf reads the resources that main.tf creates and defines three groups of outputs. Terraform prints them after the apply.](images/08-create-the-roks-v-terraform-outputs.drawio.svg)

[Download the editable diagram](images/08-create-the-roks-v-terraform-outputs.drawio.svg) to open and edit it in draw.io. Bold labels are the outputs written in this tutorial. Grey labels are the resources they read and the command that prints them.

1. The VPC, subnet and dual-NIC outputs (step 1).
2. The cluster, storage class and encryption outputs (step 2).
3. The IDs of the Key Protect, Secrets Manager, Logs and Monitoring instances (step 3).

## Before you begin

- You finished [Install the operators with Terraform](07-install-the-operators-with-terraform.md). The outputs read resources that `main.tf` defines.
- The file goes in the folder `ocp-virt-terraform`, next to `main.tf`.

## Terms used in this tutorial

- **Terraform output:** a named value that Terraform prints after an apply and that you can read later with `terraform output`.
- **Ingress hostname:** the hostname of the cluster's default router. Applications that you expose through routes use it.
- **`odf_storage_classes`:** a map that names the ODF storage class for each kind of use.
- **GUID:** the unique ID of a service instance. Several IBM Cloud commands ask for it.

## Step 1: Output the VPC and dual-NIC values

Create `outputs.tf` with the VPC outputs. `vni_vlan_id` and `vni_udn_name` repeat input variables: the first is consumed by the step that applies the `ClusterUserDefinedNetwork`, and the second by the multus network references of VMs.

```hcl
# -----------------------------------------------------------------------------
# VPC Outputs
# -----------------------------------------------------------------------------
output "vpc_id" {
  description = "VPC ID"
  value       = ibm_is_vpc.vpc.id
}

output "vpc_name" {
  description = "VPC name"
  value       = ibm_is_vpc.vpc.name
}

output "subnet_id" {
  description = "Subnet ID"
  value       = ibm_is_subnet.subnet.id
}

output "subnet_cidr" {
  description = "Subnet CIDR"
  value       = ibm_is_subnet.subnet.ipv4_cidr_block
}

output "vni_vlan_id" {
  description = "VLAN tag for the Localnet UDN; consumed by the operators submodule that applies the ClusterUserDefinedNetwork"
  value       = var.vni_vlan_id
}

output "vni_udn_name" {
  description = "ClusterUserDefinedNetwork name (consumed by VM multus network references)"
  value       = var.vni_udn_name
}
```

## Step 2: Output the cluster, storage class and encryption values

Add the cluster outputs. `kubeconfig_command` holds the command that fetches the admin kubeconfig. `odf_storage_classes` maps general, virtualization, filesystem, NFS and object use to the ODF classes. `encryption_status` reports the encryption, NFS, single replica pool and NooBaa settings that the variables chose.

```hcl
# -----------------------------------------------------------------------------
# Cluster Outputs
# -----------------------------------------------------------------------------
output "cluster_id" {
  description = "Cluster ID"
  value       = ibm_container_vpc_cluster.cluster.id
}

output "cluster_name" {
  description = "Cluster name"
  value       = ibm_container_vpc_cluster.cluster.name
}

output "cluster_ingress_hostname" {
  description = "Ingress hostname"
  value       = ibm_container_vpc_cluster.cluster.ingress_hostname
}

output "kubeconfig_command" {
  description = "Command to get kubeconfig"
  value       = "ibmcloud oc cluster config --cluster ${ibm_container_vpc_cluster.cluster.name} --admin"
}

output "odf_storage_classes" {
  description = "ODF storage classes for VMs"
  value = {
    general        = "ocs-storagecluster-ceph-rbd"
    virtualization = "ocs-storagecluster-ceph-rbd-virtualization"
    filesystem     = "ocs-storagecluster-cephfs"
    nfs            = "ocs-storagecluster-ceph-nfs"
    object         = "openshift-storage.noobaa.io"
  }
}

output "encryption_status" {
  description = "Encryption configuration status"
  value = {
    cluster_encryption      = var.cluster_encryption
    encryption_in_transit   = var.encryption_in_transit
    nfs_enabled             = var.enable_nfs
    single_replica_pool     = var.add_single_replica_pool
    noobaa_enabled          = !var.ignore_noobaa
  }
}
```

## Step 3: Output the security and observability instance IDs

Add the GUIDs of Key Protect, Secrets Manager, IBM Cloud Logs and IBM Cloud Monitoring.

```hcl
# -----------------------------------------------------------------------------
# Security & Observability Outputs
# -----------------------------------------------------------------------------
output "key_protect_instance_id" {
  description = "Key Protect instance ID"
  value       = ibm_resource_instance.kp.guid
}

output "secrets_manager_instance_id" {
  description = "Secrets Manager instance ID"
  value       = ibm_resource_instance.sm.guid
}

output "logging_instance_id" {
  description = "IBM Cloud Logs instance ID"
  value       = ibm_resource_instance.logging.guid
}

output "monitoring_instance_id" {
  description = "IBM Cloud Monitoring instance ID"
  value       = ibm_resource_instance.monitoring.guid
}
```

## Next steps

Continue with [Run the ROKS-V Terraform deployment](09-run-the-roks-v-terraform-deployment.md).

## Where these come from

- [Terraform IBM provider](https://registry.terraform.io/providers/IBM-Cloud/ibm/latest/docs)
