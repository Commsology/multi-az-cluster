# Install the Virtualization and MTV operators with Terraform

Finish main.tf with the ODF wait and checks, the OpenShift Virtualization operator with live migration settings, and the Migration Toolkit for Virtualization.

By the end of this tutorial `main.tf` also holds:

- a 15-minute wait for ODF and a check of its encryption, NFS and cluster-encryption settings;
- the `openshift-cnv` namespace, operator group, subscription and a `HyperConverged` resource that sets live migration;
- the `openshift-mtv` namespace, operator group, subscription and a `ForkliftController` resource.

Nothing is created yet: [Run the ROKS-V Terraform deployment](09-run-the-roks-v-terraform-deployment.md) applies the file. Terraform does not install the NMState Operator or apply the network manifests; that chapter says what to do after the apply.

![Terraform waits for ODF, then creates the namespace openshift-cnv with the kubevirt-hyperconverged operator and HyperConverged resource, and the namespace openshift-mtv with the mtv-operator and forklift-controller.](images/07-install-the-operators-with-terraform.drawio.svg)

[Download the editable diagram](images/07-install-the-operators-with-terraform.drawio.svg) to open it in draw.io. Grey labels were created in the previous chapters. Bold labels are created here. The numbers match the steps: 1 is the ODF wait (step 1), 2 the ODF feature check (step 2), 3 the Virtualization namespace (step 3), 4 its operator (step 4), 5 the HyperConverged resource (step 5), 6 the MTV operator (step 6) and 7 the Forklift controller (step 7).

## Before you begin

- You finished [Create the ROKS-V cluster and ODF with Terraform](06-create-the-roks-v-cluster-and-odf-with-terraform.md). The blocks in the steps use its `kubernetes` provider and the ODF add-on.
- Each block goes into `main.tf` after the previous one.

## Terms used in this tutorial

- **Operator group and subscription:** the two Operator Lifecycle Manager objects that install an operator. The group sets which namespaces the operator watches. The subscription picks the catalog, package and channel.
- **Catalog source `redhat-operators`:** the Red Hat operator catalog in the namespace `openshift-marketplace`.
- **HyperConverged:** the custom resource that deploys and configures OpenShift Virtualization (KubeVirt).
- **Live migration:** moving a running VM to another node without stopping it.
- **Eviction strategy:** what happens to a VM when its node drains. `LiveMigrate` migrates it.
- **MTV (Migration Toolkit for Virtualization):** the operator that migrates VMs from other platforms. It is based on Forklift.
- **`time_sleep`:** a Terraform resource that waits for a set time. The waits give operators time to install.
- **`null_resource` with `local-exec`:** a Terraform resource that runs a command on your machine.

## Step 1: Wait for ODF to be ready

ODF takes time to start after the add-on call returns. This resource waits 15 minutes after the add-on.

```hcl
# -----------------------------------------------------------------------------
# Wait for ODF to be ready
# -----------------------------------------------------------------------------
resource "time_sleep" "wait_for_odf" {
  depends_on      = [ibm_container_addons.odf_addon]
  create_duration = "15m"
}
```

## Step 2: Check the ODF features

The ODF add-on sets encryption in transit, NFS and cluster encryption through its parameters. This resource runs `oc` against the cluster and prints the `network:` section, the `cephnfs` resources, the `ocs-storagecluster-ceph-nfs` class and the encryption section of the StorageCluster. Each command ends with `|| true`, so a missing item prints nothing and does not stop the run. A 2-minute wait follows.

```hcl
# -----------------------------------------------------------------------------
# Verify ODF Features (encryption in transit and NFS are set via addon params)
# -----------------------------------------------------------------------------
resource "null_resource" "verify_odf_features" {
  provisioner "local-exec" {
    command = <<-EOT
      export KUBECONFIG="${data.ibm_container_cluster_config.cluster_config.config_file_path}"
      echo "Verifying ODF features..."

      # Verify encryption in transit
      echo "Checking encryption in transit..."
      oc get storagecluster ocs-storagecluster -n openshift-storage -o yaml | grep -A5 'network:' || true

      # Verify NFS is enabled
      echo "Checking NFS storage class..."
      oc get cephnfs -n openshift-storage || true
      oc get storageclass ocs-storagecluster-ceph-nfs || true

      # Verify cluster encryption
      echo "Checking cluster encryption..."
      oc get storagecluster ocs-storagecluster -n openshift-storage -o yaml | grep -A10 encryption || true

      echo "ODF feature verification complete."
    EOT
  }

  depends_on = [time_sleep.wait_for_odf]
}

resource "time_sleep" "wait_for_odf_features" {
  depends_on      = [null_resource.verify_odf_features]
  create_duration = "2m"
}
```

## Step 3: Create the Virtualization namespace

The operator installs into the namespace `openshift-cnv`. The namespace waits for the ODF checks.

```hcl
# -----------------------------------------------------------------------------
# OpenShift Virtualization Operator
# -----------------------------------------------------------------------------
resource "kubernetes_namespace" "openshift_cnv" {
  metadata {
    name = "openshift-cnv"
  }

  depends_on = [time_sleep.wait_for_odf_features]
}
```

## Step 4: Install the Virtualization operator

Create the operator group, then the subscription to `kubevirt-hyperconverged` on the `stable` channel. A 5-minute wait lets the operator install.

```hcl
resource "kubernetes_manifest" "cnv_operator_group" {
  manifest = {
    apiVersion = "operators.coreos.com/v1"
    kind       = "OperatorGroup"
    metadata = {
      name      = "kubevirt-hyperconverged-group"
      namespace = kubernetes_namespace.openshift_cnv.metadata[0].name
    }
    spec = {
      targetNamespaces = [kubernetes_namespace.openshift_cnv.metadata[0].name]
    }
  }
}

resource "kubernetes_manifest" "cnv_subscription" {
  manifest = {
    apiVersion = "operators.coreos.com/v1alpha1"
    kind       = "Subscription"
    metadata = {
      name      = "hco-operatorhub"
      namespace = kubernetes_namespace.openshift_cnv.metadata[0].name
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
```

## Step 5: Create the HyperConverged resource

The `HyperConverged` resource turns on OpenShift Virtualization. `enableCommonBootImageImport` imports the common boot images. The other settings control eviction and live migration:

| Setting | Value | Meaning |
|---|---|---|
| `evictionStrategy` | `LiveMigrate` | VMs live migrate when a node drains, instead of shutting down |
| `completionTimeoutPerGiB` | `800` | Seconds allowed per GiB of VM memory |
| `parallelMigrationsPerCluster` | `5` | Most migrations at once in the cluster |
| `parallelOutboundMigrationsPerNode` | `2` | Most migrations from one node at once |
| `progressTimeout` | `150` | Seconds without progress before a migration counts as failed |
| `bandwidthPerMigration` | `0Mi` | No bandwidth limit |
| `disableFreePageReporting` | `false` | Memory optimization stays allowed |

```hcl
resource "kubernetes_manifest" "hyperconverged" {
  manifest = {
    apiVersion = "hco.kubevirt.io/v1beta1"
    kind       = "HyperConverged"
    metadata = {
      name      = "kubevirt-hyperconverged"
      namespace = kubernetes_namespace.openshift_cnv.metadata[0].name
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
```

## Step 6: Install the MTV operator

Create the `openshift-mtv` namespace, the operator group and the subscription to `mtv-operator`. The channel comes from `var.mtv_channel` and approval is automatic. A 3-minute wait follows.

```hcl
# -----------------------------------------------------------------------------
# Migration Toolkit for Virtualization (MTV)
# -----------------------------------------------------------------------------
resource "kubernetes_namespace" "openshift_mtv" {
  metadata {
    name = "openshift-mtv"
  }

  depends_on = [time_sleep.wait_for_odf_features]
}

resource "kubernetes_manifest" "mtv_operator_group" {
  manifest = {
    apiVersion = "operators.coreos.com/v1"
    kind       = "OperatorGroup"
    metadata = {
      name      = "migration"
      namespace = kubernetes_namespace.openshift_mtv.metadata[0].name
    }
    spec = {
      targetNamespaces = [kubernetes_namespace.openshift_mtv.metadata[0].name]
    }
  }
}

resource "kubernetes_manifest" "mtv_subscription" {
  manifest = {
    apiVersion = "operators.coreos.com/v1alpha1"
    kind       = "Subscription"
    metadata = {
      name      = "mtv-operator"
      namespace = kubernetes_namespace.openshift_mtv.metadata[0].name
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
```

## Step 7: Create the Forklift controller

The `ForkliftController` resource starts MTV. `olm_managed = true` leaves the lifecycle to the operator.

```hcl
resource "kubernetes_manifest" "forklift_controller" {
  manifest = {
    apiVersion = "forklift.konveyor.io/v1beta1"
    kind       = "ForkliftController"
    metadata = {
      name      = "forklift-controller"
      namespace = kubernetes_namespace.openshift_mtv.metadata[0].name
    }
    spec = {
      olm_managed = true
    }
  }

  depends_on = [time_sleep.wait_for_mtv_operator]
}
```

## Next steps

Continue with [Create the Terraform outputs for a ROKS-V deployment](08-create-the-roks-v-terraform-outputs.md).

## Where these come from

- [Terraform IBM modules: OCP Virtualization](https://github.com/terraform-ibm-modules/terraform-ibm-ocp-virtualization)
- [Red Hat OpenShift Virtualization storage](https://docs.redhat.com/en/documentation/openshift_container_platform/4.20/html/virtualization/storage)
