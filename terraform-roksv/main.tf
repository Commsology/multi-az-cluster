# =============================================================================
# Multi-Zone OpenShift Virtualization on IBM Cloud
# =============================================================================
# Deploys a 3-zone bare metal OpenShift cluster with ODF, KMS encryption,
# OpenShift Virtualization, MTV, and Transit Gateway connectivity.
# =============================================================================

terraform {
  required_version = ">= 1.9.0"

  required_providers {
    ibm = {
      source  = "IBM-Cloud/ibm"
      version = ">= 1.70.0"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = ">= 2.23.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = ">= 2.11.0"
    }
    null = {
      source  = "hashicorp/null"
      version = ">= 3.2.0"
    }
    time = {
      source  = "hashicorp/time"
      version = ">= 0.9.0"
    }
  }
}

provider "ibm" {
  ibmcloud_api_key = var.ibmcloud_api_key
  region           = var.region
}

# -----------------------------------------------------------------------------
# Resource Group (existing)
# -----------------------------------------------------------------------------
data "ibm_resource_group" "rg" {
  name = var.resource_group_name
}

# -----------------------------------------------------------------------------
# VPC
# -----------------------------------------------------------------------------
resource "ibm_is_vpc" "vpc" {
  name                        = "${var.name_prefix}-vpc"
  resource_group              = data.ibm_resource_group.rg.id
  address_prefix_management   = "manual"
  default_network_acl_name    = "${var.name_prefix}-acl"
  default_security_group_name = "${var.name_prefix}-sg"
  default_routing_table_name  = "${var.name_prefix}-rt"
}

# -----------------------------------------------------------------------------
# Address Prefixes (one per zone)
# -----------------------------------------------------------------------------
resource "ibm_is_vpc_address_prefix" "prefix" {
  for_each = var.subnet_cidrs

  name = "${var.name_prefix}-prefix-${each.key}"
  vpc  = ibm_is_vpc.vpc.id
  zone = each.key
  cidr = each.value
}

# -----------------------------------------------------------------------------
# Subnets (one per zone, explicit CIDR)
# -----------------------------------------------------------------------------
resource "ibm_is_subnet" "subnet" {
  for_each = var.subnet_cidrs

  name            = "${var.name_prefix}-subnet-${each.key}"
  vpc             = ibm_is_vpc.vpc.id
  zone            = each.key
  ipv4_cidr_block = each.value
  resource_group  = data.ibm_resource_group.rg.id

  depends_on = [ibm_is_vpc_address_prefix.prefix]
}

# -----------------------------------------------------------------------------
# Public Gateways (one per zone) + Subnet Attachments
# -----------------------------------------------------------------------------
resource "ibm_is_public_gateway" "pgw" {
  for_each = toset(var.zones)

  name           = "${var.name_prefix}-pgw-${each.key}"
  vpc            = ibm_is_vpc.vpc.id
  zone           = each.key
  resource_group = data.ibm_resource_group.rg.id
}

resource "ibm_is_subnet_public_gateway_attachment" "pgw_attachment" {
  for_each = toset(var.zones)

  subnet         = ibm_is_subnet.subnet[each.key].id
  public_gateway = ibm_is_public_gateway.pgw[each.key].id
}

# -----------------------------------------------------------------------------
# Cloud Object Storage (required for OpenShift internal registry)
# -----------------------------------------------------------------------------
resource "ibm_resource_instance" "cos" {
  name              = "${var.name_prefix}-cos"
  service           = "cloud-object-storage"
  plan              = "standard"
  location          = "global"
  resource_group_id = data.ibm_resource_group.rg.id
}

# -----------------------------------------------------------------------------
# Key Protect (cluster + ODF encryption)
# -----------------------------------------------------------------------------
resource "ibm_resource_instance" "kp" {
  name              = "${var.name_prefix}-kp"
  service           = "kms"
  plan              = "tiered-pricing"
  location          = var.region
  resource_group_id = data.ibm_resource_group.rg.id
}

resource "ibm_kms_key" "root_key" {
  instance_id  = ibm_resource_instance.kp.guid
  key_name     = "${var.name_prefix}-root-key"
  standard_key = false
}

# Authorization: OpenShift -> Key Protect (must exist before cluster creation)
resource "ibm_iam_authorization_policy" "kp_auth" {
  source_service_name         = "containers-kubernetes"
  target_service_name         = "kms"
  target_resource_instance_id = ibm_resource_instance.kp.guid
  roles                       = ["Reader"]
}

# -----------------------------------------------------------------------------
# Secrets Manager
# -----------------------------------------------------------------------------
resource "ibm_resource_instance" "sm" {
  name              = "${var.name_prefix}-sm"
  service           = "secrets-manager"
  plan              = "standard"
  location          = var.region
  resource_group_id = data.ibm_resource_group.rg.id
}

resource "ibm_sm_secret_group" "secret_group" {
  instance_id = ibm_resource_instance.sm.guid
  name        = "${var.name_prefix}-secret-group"
  description = "Secret group for OpenShift Virtualization multi-zone cluster"
}

# -----------------------------------------------------------------------------
# Logging (IBM Cloud Logs)
# -----------------------------------------------------------------------------
resource "ibm_resource_instance" "logging" {
  name              = "${var.name_prefix}-logging"
  service           = "logs"
  plan              = "standard"
  location          = var.region
  resource_group_id = data.ibm_resource_group.rg.id
}

# -----------------------------------------------------------------------------
# Monitoring (IBM Cloud Monitoring)
# -----------------------------------------------------------------------------
resource "ibm_resource_instance" "monitoring" {
  name              = "${var.name_prefix}-monitoring"
  service           = "sysdig-monitor"
  plan              = "graduated-tier"
  location          = var.region
  resource_group_id = data.ibm_resource_group.rg.id
}

# -----------------------------------------------------------------------------
# OpenShift VPC Cluster (multi-zone bare metal)
# -----------------------------------------------------------------------------
resource "ibm_container_vpc_cluster" "cluster" {
  name              = "${var.name_prefix}-cluster"
  vpc_id            = ibm_is_vpc.vpc.id
  flavor            = var.worker_flavor
  worker_count      = var.workers_per_zone
  kube_version      = var.ocp_version
  resource_group_id = data.ibm_resource_group.rg.id
  cos_instance_crn  = ibm_resource_instance.cos.crn
  operating_system  = "RHCOS"

  # OVN-Kubernetes is the default CNI for OpenShift 4.12+ on IBM Cloud
  # No explicit argument needed — it cannot be changed

  # Service endpoints. Defaults keep the public endpoint and allow public
  # outbound egress (image pulls, updates) for a simple deploy. To harden, set
  # disable_public_service_endpoint = true (private-only master, needs VPN/TGW)
  # and disable_outbound_traffic_protection = false (needs egress via VPE/allowlist).
  disable_public_service_endpoint = var.disable_public_service_endpoint

  disable_outbound_traffic_protection = var.disable_outbound_traffic_protection

  # Key Protect encryption
  kms_config {
    instance_id      = ibm_resource_instance.kp.guid
    crk_id           = ibm_kms_key.root_key.key_id
    private_endpoint = true
  }

  wait_till = "Normal"

  # Multi-zone: one subnet per zone
  dynamic "zones" {
    for_each = var.zones
    content {
      name      = zones.value
      subnet_id = ibm_is_subnet.subnet[zones.value].id
    }
  }

  timeouts {
    create = "3h"
    delete = "2h"
  }

  depends_on = [
    ibm_iam_authorization_policy.kp_auth,
    ibm_is_subnet_public_gateway_attachment.pgw_attachment,
  ]
}

# -----------------------------------------------------------------------------
# Disable VPC Block CSI Driver (not needed with ODF local storage)
# -----------------------------------------------------------------------------
resource "null_resource" "disable_vpc_block_addon" {
  provisioner "local-exec" {
    # Pass the API key via the environment, not on the command line, so it is
    # never written into Terraform's logged command string. ibmcloud login
    # reads IBMCLOUD_API_KEY automatically.
    environment = {
      IBMCLOUD_API_KEY = var.ibmcloud_api_key
    }
    command = <<-EOT
      ibmcloud login -r ${var.region} -g ${var.resource_group_name}
      ibmcloud oc cluster addon disable vpc-block-csi-driver -c ${ibm_container_vpc_cluster.cluster.name} -f || true
    EOT
  }

  depends_on = [ibm_container_vpc_cluster.cluster]
}

# -----------------------------------------------------------------------------
# Register Secrets Manager with cluster (not a cluster-creation argument)
# -----------------------------------------------------------------------------
resource "null_resource" "register_secrets_manager" {
  provisioner "local-exec" {
    # Pass the API key via the environment, not on the command line.
    environment = {
      IBMCLOUD_API_KEY = var.ibmcloud_api_key
    }
    command = <<-EOT
      ibmcloud login -r ${var.region} -g ${var.resource_group_name}
      ibmcloud oc ingress instance register --cluster ${ibm_container_vpc_cluster.cluster.name} --crn ${ibm_resource_instance.sm.crn} --is-default || true
    EOT
  }

  depends_on = [ibm_container_vpc_cluster.cluster]
}

# -----------------------------------------------------------------------------
# KMS Secret for ODF Encryption (must exist before ODF addon)
# -----------------------------------------------------------------------------
resource "kubernetes_namespace_v1" "openshift_storage" {
  metadata {
    name = "openshift-storage"
  }

  depends_on = [ibm_container_vpc_cluster.cluster]
}

resource "kubernetes_secret_v1" "ibm_kp_secret" {
  metadata {
    name      = "ibm-kp-secret"
    namespace = kubernetes_namespace_v1.openshift_storage.metadata[0].name
  }

  data = {
    # Dedicated Reader-only Service ID key; required, with no fallback to the deploy key.
    IBM_KP_SERVICE_API_KEY   = var.kp_service_id_api_key
    IBM_KP_CUSTOMER_ROOT_KEY = ibm_kms_key.root_key.key_id
  }

  type = "Opaque"

  depends_on = [kubernetes_namespace_v1.openshift_storage]
}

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
      "odfDeploy"           = "true"
      "osdSize"             = var.osd_size
      "osdStorageClassName" = "localblock"
      "numOfOsd"            = var.num_of_osd
      "billingType"         = "advanced"
      "autoDiscoverDevices" = "true"
      "resourceProfile"     = var.resource_profile
      "workerNodes"         = "all"

      # Storage Options
      "enableNFS"                       = tostring(var.enable_nfs)
      "useCephRBDAsDefaultStorageClass" = tostring(var.use_ceph_rbd_as_default)
      "ignoreNoobaa"                    = tostring(var.ignore_noobaa)
      "disableNoobaaLB"                 = tostring(var.disable_noobaa_lb)
      "addSingleReplicaPool"            = tostring(var.add_single_replica_pool)

      # Encryption (Key Protect)
      "clusterEncryption"   = tostring(var.cluster_encryption)
      "encryptionInTransit" = tostring(var.encryption_in_transit)
      "hpcsEncryption"      = tostring(var.cluster_encryption)
      "hpcsSecretName"      = kubernetes_secret_v1.ibm_kp_secret.metadata[0].name
      "hpcsInstanceId"      = ibm_resource_instance.kp.guid
      "hpcsServiceName"     = ibm_resource_instance.kp.name
      "hpcsBaseUrl"         = "https://${var.region}.kms.cloud.ibm.com"
      "hpcsTokenUrl"        = "https://iam.cloud.ibm.com/oidc/token"

      # Node Management
      "taintNodes" = tostring(var.taint_nodes)
    })
  }

  timeouts {
    create = "2h"
  }

  depends_on = [
    ibm_container_vpc_cluster.cluster,
    kubernetes_secret_v1.ibm_kp_secret,
    null_resource.disable_vpc_block_addon,
  ]
}

# -----------------------------------------------------------------------------
# Cluster Configuration (feeds kubernetes + helm providers)
# Must depend on cluster only (not ODF) to avoid cycle with KMS secret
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

# -----------------------------------------------------------------------------
# ODF Verification
# -----------------------------------------------------------------------------
resource "time_sleep" "wait_for_odf" {
  depends_on      = [ibm_container_addons.odf_addon]
  create_duration = "15m"
}

resource "null_resource" "verify_odf" {
  provisioner "local-exec" {
    command = <<-EOT
      export KUBECONFIG="${data.ibm_container_cluster_config.cluster_config.config_file_path}"
      echo "Verifying ODF deployment..."

      echo "Checking encryption in transit..."
      oc get storagecluster ocs-storagecluster -n openshift-storage -o yaml | grep -A5 'network:' || true

      echo "Checking NFS storage class..."
      oc get cephnfs -n openshift-storage || true
      oc get storageclass ocs-storagecluster-ceph-nfs || true

      echo "Checking cluster encryption..."
      oc get storagecluster ocs-storagecluster -n openshift-storage -o yaml | grep -A10 encryption || true

      echo "ODF verification complete."
    EOT
  }

  depends_on = [time_sleep.wait_for_odf]
}

resource "time_sleep" "wait_for_odf_verification" {
  depends_on      = [null_resource.verify_odf]
  create_duration = "2m"
}

# -----------------------------------------------------------------------------
# OpenShift Virtualization Operator
# -----------------------------------------------------------------------------
resource "kubernetes_namespace_v1" "openshift_cnv" {
  metadata {
    name = "openshift-cnv"
  }

  depends_on = [time_sleep.wait_for_odf_verification]
}

resource "kubernetes_manifest" "cnv_operator_group" {
  manifest = {
    apiVersion = "operators.coreos.com/v1"
    kind       = "OperatorGroup"
    metadata = {
      name      = "kubevirt-hyperconverged-group"
      namespace = kubernetes_namespace_v1.openshift_cnv.metadata[0].name
    }
    spec = {
      targetNamespaces = [kubernetes_namespace_v1.openshift_cnv.metadata[0].name]
    }
  }
}

resource "kubernetes_manifest" "cnv_subscription" {
  manifest = {
    apiVersion = "operators.coreos.com/v1alpha1"
    kind       = "Subscription"
    metadata = {
      name      = "hco-operatorhub"
      namespace = kubernetes_namespace_v1.openshift_cnv.metadata[0].name
    }
    spec = {
      source          = "redhat-operators"
      sourceNamespace = "openshift-marketplace"
      name            = "kubevirt-hyperconverged"
      channel         = "stable"
    }
  }

  depends_on = [kubernetes_manifest.cnv_operator_group]
}

resource "time_sleep" "wait_for_cnv_operator" {
  depends_on      = [kubernetes_manifest.cnv_subscription]
  create_duration = "5m"
}

resource "kubernetes_manifest" "hyperconverged" {
  manifest = {
    apiVersion = "hco.kubevirt.io/v1beta1"
    kind       = "HyperConverged"
    metadata = {
      name      = "kubevirt-hyperconverged"
      namespace = kubernetes_namespace_v1.openshift_cnv.metadata[0].name
    }
    spec = {
      featureGates = {
        enableCommonBootImageImport = true
      }
      evictionStrategy = "LiveMigrate"
      liveMigrationConfig = {
        completionTimeoutPerGiB           = 800
        parallelMigrationsPerCluster      = 5
        parallelOutboundMigrationsPerNode = 2
        progressTimeout                   = 150
        bandwidthPerMigration             = "0Mi"
      }
      virtualMachineOptions = {
        disableFreePageReporting = false
      }
    }
  }

  depends_on = [time_sleep.wait_for_cnv_operator]
}

# -----------------------------------------------------------------------------
# Migration Toolkit for Virtualization (MTV)
# -----------------------------------------------------------------------------
resource "kubernetes_namespace_v1" "openshift_mtv" {
  metadata {
    name = "openshift-mtv"
  }

  depends_on = [time_sleep.wait_for_odf_verification]
}

resource "kubernetes_manifest" "mtv_operator_group" {
  manifest = {
    apiVersion = "operators.coreos.com/v1"
    kind       = "OperatorGroup"
    metadata = {
      name      = "migration"
      namespace = kubernetes_namespace_v1.openshift_mtv.metadata[0].name
    }
    spec = {
      targetNamespaces = [kubernetes_namespace_v1.openshift_mtv.metadata[0].name]
    }
  }
}

resource "kubernetes_manifest" "mtv_subscription" {
  manifest = {
    apiVersion = "operators.coreos.com/v1alpha1"
    kind       = "Subscription"
    metadata = {
      name      = "mtv-operator"
      namespace = kubernetes_namespace_v1.openshift_mtv.metadata[0].name
    }
    spec = {
      channel             = var.mtv_channel
      installPlanApproval = "Automatic"
      name                = "mtv-operator"
      source              = "redhat-operators"
      sourceNamespace     = "openshift-marketplace"
    }
  }

  depends_on = [kubernetes_manifest.mtv_operator_group]
}

resource "time_sleep" "wait_for_mtv_operator" {
  depends_on      = [kubernetes_manifest.mtv_subscription]
  create_duration = "3m"
}

resource "kubernetes_manifest" "forklift_controller" {
  manifest = {
    apiVersion = "forklift.konveyor.io/v1beta1"
    kind       = "ForkliftController"
    metadata = {
      name      = "forklift-controller"
      namespace = kubernetes_namespace_v1.openshift_mtv.metadata[0].name
    }
    spec = {
      olm_managed = true
    }
  }

  depends_on = [time_sleep.wait_for_mtv_operator]
}

# -----------------------------------------------------------------------------
# Transit Gateway Connection
# -----------------------------------------------------------------------------
resource "ibm_tg_connection" "vpc_connection" {
  gateway      = var.tgw_id
  network_type = "vpc"
  name         = "${var.name_prefix}-tgw-conn"
  network_id   = ibm_is_vpc.vpc.crn

  depends_on = [ibm_container_vpc_cluster.cluster]
}
