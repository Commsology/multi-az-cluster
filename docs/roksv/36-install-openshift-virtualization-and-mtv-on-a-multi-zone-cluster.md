# Install OpenShift Virtualization and MTV on a ROKS-V cluster

Install the OpenShift Virtualization operator with live-migration settings and the MTV operator, and wait until each reports that it is ready.

By the end of this tutorial you will have:

- the OpenShift Virtualization operator in the namespace `openshift-cnv`, with its CSV in the phase `Succeeded`;
- a `HyperConverged` resource that reports `Available` and sets `evictionStrategy: LiveMigrate`;
- the MTV operator in the namespace `openshift-mtv`, with its CSV `Succeeded`;
- a `ForkliftController` resource that reports `Successful`.

![On the cluster ocp-virt-mz-cluster, the namespace openshift-cnv holds the OpenShift Virtualization operator and the HyperConverged resource, and the namespace openshift-mtv holds the MTV operator and the ForkliftController resource. Both use the ODF storage built in chapter 35.](images/36-install-openshift-virtualization-and-mtv-on-a-multi-zone-cluster.drawio.svg)

[Download the editable diagram](images/36-install-openshift-virtualization-and-mtv-on-a-multi-zone-cluster.drawio.svg) to open it in draw.io. Bold labels with a number are created in this chapter. Grey labels were built in earlier chapters.

1. The OpenShift Virtualization operator, installed through its subscription (steps 1 and 2).
2. The `HyperConverged` resource with the live-migration settings (steps 3 and 4).
3. The MTV operator, installed through its subscription (steps 5 to 7).
4. The `ForkliftController` resource (steps 8 and 9).

## Before you begin

- You finished [Enable ODF with zone failure domains on a ROKS-V cluster](35-enable-odf-with-zone-failure-domains.md).
- The variable block from chapter 31 is loaded, with `MTV_CHANNEL`, and so are `log` and `wait_for_state`.
- The single-zone versions of these steps are in [Install NMState and OpenShift Virtualization](15-install-nmstate-and-openshift-virtualization.md) and [Install the Migration Toolkit for Virtualization](17-install-the-migration-toolkit-for-virtualization.md). They use `oc get csv -w` instead of `wait_for_state` and install NMState in the same chapter. The multi-zone guide does not install NMState or the dual-NIC network.

## Terms used in this tutorial

- **Operator and OLM:** an operator is software that manages an application on the cluster. The Operator Lifecycle Manager (OLM) installs operators from a catalog.
- **OperatorGroup and Subscription:** the OperatorGroup says which namespaces an operator watches. The Subscription says which operator, from which catalog source and channel, to install.
- **CSV:** a ClusterServiceVersion, the record of an installed operator version. Its phase is `Succeeded` when the install is complete.
- **HyperConverged:** the custom resource that deploys OpenShift Virtualization (KubeVirt).
- **MTV and Forklift:** the Migration Toolkit for Virtualization, which migrates VMs from other platforms. Forklift is the upstream project, and the `ForkliftController` resource deploys it.
- **Eviction strategy:** what happens to a VM when its node is drained. `LiveMigrate` moves the VM to another node while it runs.

## Step 1: Create the OpenShift Virtualization namespace and subscription

Create the namespace `openshift-cnv`, an OperatorGroup that watches that namespace, and a Subscription to the `kubevirt-hyperconverged` operator on the `stable` channel.

```bash
cat << 'EOF' | oc apply -f -
apiVersion: v1
kind: Namespace
metadata:
  name: openshift-cnv
---
apiVersion: operators.coreos.com/v1
kind: OperatorGroup
metadata:
  name: kubevirt-hyperconverged-group
  namespace: openshift-cnv
spec:
  targetNamespaces:
    - openshift-cnv
---
apiVersion: operators.coreos.com/v1alpha1
kind: Subscription
metadata:
  name: hco-operatorhub
  namespace: openshift-cnv
spec:
  source: redhat-operators
  sourceNamespace: openshift-marketplace
  name: kubevirt-hyperconverged
  channel: "stable"
EOF
```

## Step 2: Wait for the operator

Wait until the CSV of the operator is `Succeeded`. `wait_for_state` checks every 30 seconds, up to 40 times.

```bash
log "Waiting for OpenShift Virtualization operator CSV..."
wait_for_state "CNV operator CSV" \
  "oc get csv -n openshift-cnv -o jsonpath='{.items[0].status.phase}' 2>/dev/null || echo 'Pending'" \
  "Succeeded" 30 40
```

## Step 3: Deploy the HyperConverged resource

Create the `HyperConverged` resource. It turns on the import of common boot images and sets the eviction strategy and the live-migration limits of table 1.

```bash
log "Deploying HyperConverged CR..."
cat << 'EOF' | oc apply -f -
apiVersion: hco.kubevirt.io/v1beta1
kind: HyperConverged
metadata:
  name: kubevirt-hyperconverged
  namespace: openshift-cnv
spec:
  featureGates:
    enableCommonBootImageImport: true
  evictionStrategy: LiveMigrate
  liveMigrationConfig:
    completionTimeoutPerGiB: 800
    parallelMigrationsPerCluster: 5
    parallelOutboundMigrationsPerNode: 2
    progressTimeout: 150
    bandwidthPerMigration: 0Mi
  virtualMachineOptions:
    disableFreePageReporting: false
EOF
```

| Setting | Value | Description |
|---|---|---|
| `evictionStrategy` | `LiveMigrate` | VMs migrate automatically during a node drain. |
| `completionTimeoutPerGiB` | `800` | Seconds allowed per GiB of VM memory. |
| `parallelMigrationsPerCluster` | `5` | Maximum concurrent migrations in the cluster. |
| `parallelOutboundMigrationsPerNode` | `2` | Maximum migrations that leave one node at the same time. |
| `progressTimeout` | `150` | Seconds without progress before a migration fails. |
| `bandwidthPerMigration` | `0Mi` | No limit: a migration uses all available bandwidth. |
| `disableFreePageReporting` | `false` | Free page reporting stays on, which allows memory optimization. |

Live migration happens only within the same zone. A VM cannot migrate to another zone, because a Ceph RBD volume is zone-local from the point of view of the host. If a zone goes down, the VMs of that zone restart on surviving nodes in other zones, which reach the data through the ODF replicas.

## Step 4: Wait for HyperConverged

Wait until the `Available` condition is `True`.

```bash
log "Waiting for HyperConverged to become Available..."
wait_for_state "HyperConverged" \
  "oc get hyperconverged kubevirt-hyperconverged -n openshift-cnv -o jsonpath='{.status.conditions[?(@.type==\"Available\")].status}' 2>/dev/null || echo 'False'" \
  "True" 30 40

log "OpenShift Virtualization installed"
```

The last line prints `OpenShift Virtualization installed`.

## Step 5: Create the MTV namespace and OperatorGroup

Create the namespace `openshift-mtv` and an OperatorGroup named `migration` that watches it.

```bash
cat << 'EOF' | oc apply -f -
apiVersion: v1
kind: Namespace
metadata:
  name: openshift-mtv
---
apiVersion: operators.coreos.com/v1
kind: OperatorGroup
metadata:
  name: migration
  namespace: openshift-mtv
spec:
  targetNamespaces:
    - openshift-mtv
EOF
```

## Step 6: Create the MTV subscription

Subscribe to the `mtv-operator` on the channel in `MTV_CHANNEL` (`release-v2.11`). `installPlanApproval: Automatic` installs updates of that channel without asking.

```bash
cat << EOF | oc apply -f -
apiVersion: operators.coreos.com/v1alpha1
kind: Subscription
metadata:
  name: mtv-operator
  namespace: openshift-mtv
spec:
  channel: ${MTV_CHANNEL}
  installPlanApproval: Automatic
  name: mtv-operator
  source: redhat-operators
  sourceNamespace: openshift-marketplace
EOF
```

This heredoc has no quotes around `EOF`, so the shell replaces `${MTV_CHANNEL}` before `oc` reads it.

## Step 7: Wait for the MTV operator

Wait until the CSV of the MTV operator is `Succeeded`.

```bash
log "Waiting for MTV operator CSV..."
wait_for_state "MTV operator CSV" \
  "oc get csv -n openshift-mtv -o jsonpath='{.items[0].status.phase}' 2>/dev/null || echo 'Pending'" \
  "Succeeded" 30 40
```

## Step 8: Deploy the ForkliftController

Create the `ForkliftController` resource named `forklift-controller`. `olm_managed: true` lets the operator manage it.

```bash
log "Deploying ForkliftController CR..."
cat << 'EOF' | oc apply -f -
apiVersion: forklift.konveyor.io/v1beta1
kind: ForkliftController
metadata:
  name: forklift-controller
  namespace: openshift-mtv
spec:
  olm_managed: true
EOF
```

## Step 9: Wait for the ForkliftController

Wait until its `Successful` condition is `True`.

```bash
log "Waiting for ForkliftController..."
wait_for_state "ForkliftController" \
  "oc get forkliftcontroller forklift-controller -n openshift-mtv -o jsonpath='{.status.conditions[?(@.type==\"Successful\")].status}' 2>/dev/null || echo 'False'" \
  "True" 30 40

log "MTV installed"
```

The last line prints `MTV installed`.

## Next steps

[Connect a ROKS-V cluster to Transit Gateway and set the default storage class](37-connect-to-transit-gateway-and-set-the-default-storage-class.md) is the next chapter. To remove both operators, see [Clean up a multi-zone ROKS-V deployment](40-clean-up-a-multi-zone-roks-v-deployment.md).

## Where these come from

- [Red Hat OpenShift Virtualization documentation](https://docs.redhat.com/en/documentation/openshift_container_platform/4.20/html/virtualization/index)
- [Red Hat Migration Toolkit for Virtualization documentation](https://docs.redhat.com/en/documentation/migration_toolkit_for_virtualization)
