# Create the ROKS-V cluster and ODF with Terraform

Add the bare metal OpenShift cluster, the CSI driver settings, the Key Protect secret and the ODF add-on to main.tf, and connect the Kubernetes provider.

By the end of this tutorial `main.tf` also holds:

- an `ibm_container_vpc_cluster` with bare metal workers, Key Protect encryption, and a step that registers Secrets Manager with the cluster;
- a step that disables the VPC Block CSI driver, and a commented-out block that enables the VPC File CSI driver;
- the `openshift-storage` namespace and the `ibm-kp-secret` secret that ODF reads;
- the `openshift-data-foundation` add-on with local NVMe storage, encryption, NFS and object storage options;
- the cluster configuration and the Kubernetes and Helm providers that use it.

Nothing is created yet: [Run the ROKS-V Terraform deployment](09-run-the-roks-v-terraform-deployment.md) applies the file.

![Terraform creates the cluster ocp-virt-cluster in subnet ocp-virt-subnet, the namespace openshift-storage with the secret ibm-kp-secret, and the ODF add-on on the workers.](images/06-create-the-roks-v-cluster-and-odf-with-terraform.drawio.svg)

[Download the editable diagram](images/06-create-the-roks-v-cluster-and-odf-with-terraform.drawio.svg) to open it in draw.io. Grey labels were created in the previous chapter. Bold labels are created here. The numbers match the steps: 1 is the cluster (step 1), 2 the disabled VPC Block CSI driver (step 2), 3 the optional File CSI driver (step 3), 4 the Key Protect secret (step 4), 5 the ODF add-on (step 5) and 6 the cluster configuration for the Kubernetes provider (step 6).

## Before you begin

- You finished [Create the ROKS-V network and services with Terraform](05-create-the-roks-v-network-and-services-with-terraform.md). The blocks in the steps refer to resources from that chapter.
- Each block goes into `main.tf` after the previous one.

## Terms used in this tutorial

- **Bare metal worker:** a physical server used as a worker. It takes 2 to 3 hours to provision, which is why the cluster resource sets long timeouts.
- **CNI (container network interface):** the cluster network plug-in. `OVNKubernetes` is required for live migration.
- **Service endpoint:** the public or private address of the cluster API. This cluster has both.
- **Outbound traffic protection:** a cluster setting that blocks outbound traffic from pods. It is disabled so that image pulls and updates work.
- **CSI driver add-on:** an IBM Cloud add-on that provides VPC Block or VPC File storage. ODF local storage replaces VPC Block here.
- **`localblock`:** the storage class of the local NVMe volumes that ODF turns into OSDs.
- **Cluster config data source:** a Terraform data source that reads the cluster's address, token and certificate, so that other providers can connect.

## Step 1: Create the cluster

Create the cluster in the VPC with bare metal workers. It uses the RHCOS operating system. OpenShift 4.12 and later use the OVN-Kubernetes CNI by default, and the resource has no argument to change it. `disable_public_service_endpoint = false` keeps the public endpoint, and `disable_outbound_traffic_protection = true` allows outbound access. The `kms_config` block encrypts the cluster with the Key Protect root key through the private endpoint. The cluster resource has no argument for Secrets Manager. The second resource in the block runs the CLI to register the Secrets Manager instance as the default Ingress instance. The command ends with `|| true`, so an existing registration does not stop the run. `wait_till = "Normal"` makes Terraform wait for a ready cluster. The create timeout is 3 hours and the delete timeout 2 hours.

```hcl
# -----------------------------------------------------------------------------
# OpenShift VPC Cluster with Bare Metal Workers
# -----------------------------------------------------------------------------
resource "ibm_container_vpc_cluster" "cluster" {
  name              = var.cluster_name
  vpc_id            = ibm_is_vpc.vpc.id
  flavor            = var.worker_flavor
  worker_count      = var.workers_per_zone
  kube_version      = var.ocp_version
  resource_group_id = data.ibm_resource_group.rg.id
  cos_instance_crn  = ibm_resource_instance.cos.crn
  operating_system  = "RHCOS"

  # OVN-Kubernetes is the default CNI on OpenShift 4.12 and later.
  # The cluster resource has no argument for it.

  # Service endpoints (both public and private)
  disable_public_service_endpoint = false

  # Allow public outbound access (required for image pulls, updates)
  disable_outbound_traffic_protection = true

  # Key Protect encryption
  kms_config {
    instance_id      = ibm_resource_instance.kp.guid
    crk_id           = ibm_kms_key.root_key.key_id
    private_endpoint = true
  }

  # Wait for cluster to be fully ready (bare metal takes longer)
  wait_till = "Normal"

  zones {
    name      = var.zone
    subnet_id = ibm_is_subnet.subnet.id
  }

  timeouts {
    create = "3h"
    delete = "2h"
  }

  depends_on = [ibm_iam_authorization_policy.kp_auth]
}

# Register Secrets Manager with the cluster (not a cluster-creation argument)
resource "null_resource" "register_secrets_manager" {
  provisioner "local-exec" {
    command = <<-EOT
      ibmcloud login --apikey ${var.ibmcloud_api_key} -r ${var.region} -g ${var.resource_group}
      ibmcloud oc ingress instance register --cluster ${ibm_container_vpc_cluster.cluster.name} --crn ${ibm_resource_instance.sm.crn} --is-default || true
    EOT
  }

  depends_on = [ibm_container_vpc_cluster.cluster]
}
```

## Step 2: Disable the VPC Block CSI driver

The deployment does not use the default VPC Block CSI driver, because ODF local storage serves the VMs. The first resource names the driver version `5.2` and sets `manage_all_addons = false`, so that only the named add-on is managed. The second resource runs the CLI to disable the driver, because the first alone may not disable it. The command ends with `|| true`, so an already disabled driver does not stop the run.

```hcl
# -----------------------------------------------------------------------------
# Disable VPC Block CSI Driver (not needed with ODF local storage)
# -----------------------------------------------------------------------------
resource "ibm_container_addons" "disable_vpc_block" {
  cluster = ibm_container_vpc_cluster.cluster.id

  # Disable the default VPC Block CSI Driver
  addons {
    name    = "vpc-block-csi-driver"
    version = "5.2"  # Specify version to disable
  }

  # Set manage_all_addons to false to only manage specified addons
  manage_all_addons = false

  depends_on = [ibm_container_vpc_cluster.cluster]
}

# Note: To completely disable, you may need to use a null_resource with CLI
resource "null_resource" "disable_vpc_block_addon" {
  provisioner "local-exec" {
    command = <<-EOT
      ibmcloud login --apikey ${var.ibmcloud_api_key} -r ${var.region} -g ${var.resource_group}
      ibmcloud oc cluster addon disable vpc-block-csi-driver -c ${ibm_container_vpc_cluster.cluster.name} -f || true
    EOT
  }

  depends_on = [ibm_container_vpc_cluster.cluster]
}
```

## Step 3: Keep the VPC File CSI driver block for later

IBM Cloud File Storage needs the VPC File CSI driver. The block is commented out. Remove the comment marks if you need IBM Cloud managed NFS storage. The version comes from `vpc_file_csi_version`.

```hcl
# -----------------------------------------------------------------------------
# Enable VPC File CSI Driver (optional - for IBM Cloud File Storage)
# Uncomment if you need IBM Cloud managed NFS storage
# -----------------------------------------------------------------------------
# resource "ibm_container_addons" "vpc_file_addon" {
#   cluster = ibm_container_vpc_cluster.cluster.id
#
#   addons {
#     name    = "vpc-file-csi-driver"
#     version = var.vpc_file_csi_version
#   }
#
#   depends_on = [ibm_container_vpc_cluster.cluster]
# }
```

## Step 4: Create the Key Protect secret for ODF

ODF encryption reads a secret named `ibm-kp-secret` in the `openshift-storage` namespace. It must exist before the ODF add-on. The secret holds the API key and the root key ID.

```hcl
# -----------------------------------------------------------------------------
# KMS Secret for ODF Encryption (must be created before ODF addon)
# -----------------------------------------------------------------------------
resource "kubernetes_namespace" "openshift_storage" {
  metadata {
    name = "openshift-storage"
  }

  depends_on = [ibm_container_vpc_cluster.cluster]
}

resource "kubernetes_secret" "ibm_kp_secret" {
  metadata {
    name      = "ibm-kp-secret"
    namespace = kubernetes_namespace.openshift_storage.metadata[0].name
  }

  data = {
    IBM_KP_SERVICE_API_KEY    = var.kp_service_id_api_key
    IBM_KP_CUSTOMER_ROOT_KEY  = ibm_kms_key.root_key.key_id
  }

  type = "Opaque"

  depends_on = [kubernetes_namespace.openshift_storage]
}
```

## Step 5: Enable the ODF add-on

Add the `openshift-data-foundation` add-on. The `parameters_json` object sets the ODF options that the table after the code lists. The create timeout is 2 hours.

```hcl
# -----------------------------------------------------------------------------
# ODF Add-on
# -----------------------------------------------------------------------------
resource "ibm_container_addons" "odf_addon" {
  cluster = ibm_container_vpc_cluster.cluster.id

  addons {
    name    = "openshift-data-foundation"
    version = var.odf_version

    parameters_json = jsonencode({
      # Deployment
      "odfDeploy"                       = "true"
      "osdSize"                         = var.osd_size
      "osdStorageClassName"             = "localblock"
      "numOfOsd"                        = var.num_of_osd
      "billingType"                     = "advanced"
      "autoDiscoverDevices"             = "true"
      "resourceProfile"                 = var.resource_profile
      "workerNodes"                     = "all"

      # Storage Options
      "enableNFS"                       = tostring(var.enable_nfs)
      "useCephRBDAsDefaultStorageClass" = tostring(var.use_ceph_rbd_as_default)
      "ignoreNoobaa"                    = tostring(var.ignore_noobaa)
      "disableNoobaaLB"                 = tostring(var.disable_noobaa_lb)
      "addSingleReplicaPool"            = tostring(var.add_single_replica_pool)

      # Encryption
      "clusterEncryption"               = tostring(var.cluster_encryption)
      "encryptionInTransit"             = tostring(var.encryption_in_transit)
      "hpcsEncryption"                  = tostring(var.cluster_encryption)
      "hpcsSecretName"                  = kubernetes_secret.ibm_kp_secret.metadata[0].name
      "hpcsInstanceId"                  = ibm_resource_instance.kp.guid
      "hpcsServiceName"                 = ibm_resource_instance.kp.name
      "hpcsBaseUrl"                     = "https://${var.region}.kms.cloud.ibm.com"
      "hpcsTokenUrl"                    = "https://iam.cloud.ibm.com/oidc/token"

      # Node Management
      "taintNodes"                      = tostring(var.taint_nodes)
    })
  }

  timeouts {
    create = "2h"
  }

  depends_on = [ibm_container_vpc_cluster.cluster, kubernetes_secret.ibm_kp_secret]
}
```

| Parameter | Value | Meaning |
|---|---|---|
| `odfDeploy` | `"true"` | Deploy ODF |
| `osdSize`, `numOfOsd` | `var.osd_size`, `var.num_of_osd` | Size of each OSD and number of OSDs per node |
| `osdStorageClassName` | `"localblock"` | Use the local NVMe volumes |
| `billingType` | `"advanced"` | ODF billing type |
| `autoDiscoverDevices` | `"true"` | Find new local drives automatically |
| `resourceProfile` | `var.resource_profile` | `balanced`, `lean` or `performance` |
| `workerNodes` | `"all"` | Use every worker |
| `enableNFS` | `var.enable_nfs` | Create the NFS storage class |
| `useCephRBDAsDefaultStorageClass` | `var.use_ceph_rbd_as_default` | Make `ocs-storagecluster-ceph-rbd` the default class |
| `ignoreNoobaa` | `var.ignore_noobaa` | Skip NooBaa/MCG when `true` |
| `disableNoobaaLB` | `var.disable_noobaa_lb` | Use NooBaa internally only when `true` |
| `addSingleReplicaPool` | `var.add_single_replica_pool` | Add a pool with no redundancy |
| `clusterEncryption` | `var.cluster_encryption` | Encrypt OSD volumes at rest |
| `encryptionInTransit` | `var.encryption_in_transit` | Ceph msgr2 secure mode |
| `hpcsEncryption`, `hpcsSecretName`, `hpcsInstanceId`, `hpcsServiceName`, `hpcsBaseUrl`, `hpcsTokenUrl` | Key Protect values | The key management service that holds the root key. `hpcsBaseUrl` is `https://<region>.kms.cloud.ibm.com`. |
| `taintNodes` | `var.taint_nodes` | Taint workers for ODF-only workloads |

## Step 6: Read the cluster configuration and connect the providers

Read the cluster's address, token and certificate with the admin credentials. This data source depends on the cluster only, not on the ODF add-on: the Key Protect secret in step 4 uses the `kubernetes` provider and the ODF add-on depends on that secret, so a dependency on the add-on would make a cycle. Then configure the `kubernetes` and `helm` providers with them. The operator resources in the next chapter use these providers.

```hcl
# -----------------------------------------------------------------------------
# Cluster Configuration for Kubernetes/Helm Providers
# Depends on the cluster only (not ODF) to avoid a cycle with the KMS secret
# -----------------------------------------------------------------------------
data "ibm_container_cluster_config" "cluster_config" {
  cluster_name_id   = ibm_container_vpc_cluster.cluster.id
  resource_group_id = data.ibm_resource_group.rg.id
  admin             = true
}

provider "kubernetes" {
  host                   = data.ibm_container_cluster_config.cluster_config.host
  token                  = data.ibm_container_cluster_config.cluster_config.token
  cluster_ca_certificate = data.ibm_container_cluster_config.cluster_config.ca_certificate
}

provider "helm" {
  kubernetes {
    host                   = data.ibm_container_cluster_config.cluster_config.host
    token                  = data.ibm_container_cluster_config.cluster_config.token
    cluster_ca_certificate = data.ibm_container_cluster_config.cluster_config.ca_certificate
  }
}
```

## Next steps

Continue with [Install the operators with Terraform](07-install-the-operators-with-terraform.md).

## Where these come from

- [Terraform IBM provider: ibm_container_addons](https://registry.terraform.io/providers/IBM-Cloud/ibm/latest/docs/resources/container_addons)
- [IBM Cloud ODF deployment](https://cloud.ibm.com/docs/openshift?topic=openshift-deploy-odf-vpc)
- [IBM Cloud ODF VPC configuration](https://github.com/ibm-cloud-docs/openshift/blob/master/openshift_storage_odf_vpc.md)
- [IBM Cloud cluster encryption](https://cloud.ibm.com/docs/openshift?topic=openshift-encryption)
