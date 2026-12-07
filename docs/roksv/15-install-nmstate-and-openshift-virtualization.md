# Install NMState and OpenShift Virtualization on ROKS-V

Install the NMState and OpenShift Virtualization operators, deploy HyperConverged with live migration, and make the virtualization storage class the default.

By the end of this tutorial you will have:

- the NMState Operator running, with the `nmstate-handler` daemon set rolled out on every node;
- the OpenShift Virtualization Operator in `openshift-cnv`, with a HyperConverged resource that live migrates VMs when a node drains;
- `ocs-storagecluster-ceph-rbd-virtualization` as the only default storage class.

![In the cluster ocp-virt-cluster, the operator openshift-nmstate runs a handler on each worker. The operator openshift-cnv deploys the HyperConverged resource kubevirt-hyperconverged. The storage class ocs-storagecluster-ceph-rbd-virtualization from ODF is the default.](images/15-install-nmstate-and-openshift-virtualization.drawio.svg)

[Download the editable diagram](images/15-install-nmstate-and-openshift-virtualization.drawio.svg) to open and edit it in draw.io. Grey labels were built in earlier chapters. Bold labels are created here.

1. The NMState Operator (steps 1 and 2). NMState must come first so that its handler is ready for the network policies in chapter 16.
2. The `nmstate-handler` daemon set on every worker (steps 3 and 4).
3. The OpenShift Virtualization Operator (steps 5 and 6).
4. The HyperConverged resource (steps 7 and 8).
5. The default storage class (step 9).

## Before you begin

- [Enable ODF on local NVMe storage in a ROKS-V cluster](13-enable-odf-on-local-nvme.md) is done. The storage class `ocs-storagecluster-ceph-rbd-virtualization` exists.
- `source ocp-virt.env` has run in this shell, and you are logged in to the cluster with `oc`.

## Terms used in this tutorial

- **Operator:** software that installs and manages an application in the cluster.
- **OperatorGroup and Subscription:** the two resources that install an operator from a catalog. The OperatorGroup says which namespaces the operator watches. The Subscription names the operator, its channel and its catalog.
- **CSV:** a ClusterServiceVersion, the record of one installed operator version. Its phase is `Succeeded` when the operator is installed.
- **NMState:** a way to describe node network settings as Kubernetes resources.
- **HyperConverged:** the resource that tells the OpenShift Virtualization Operator to deploy OpenShift Virtualization (KubeVirt).
- **Live migration:** moving a running VM to another node without stopping it.
- **Eviction strategy:** what happens to a VM when its node drains. `LiveMigrate` moves the VM.

## Step 1: Create the NMState Operator subscription

NMState configures the `br-eth1` bridge on every worker in chapter 16. Install it first. The command creates the namespace, the operator group and the subscription on the `stable` channel of the `redhat-operators` catalog.

```bash
cat << 'EOF' | oc apply -f -
apiVersion: v1
kind: Namespace
metadata:
  name: openshift-nmstate
  labels:
    openshift.io/cluster-monitoring: "true"
---
apiVersion: operators.coreos.com/v1
kind: OperatorGroup
metadata:
  name: openshift-nmstate
  namespace: openshift-nmstate
spec:
  targetNamespaces:
    - openshift-nmstate
---
apiVersion: operators.coreos.com/v1alpha1
kind: Subscription
metadata:
  name: kubernetes-nmstate-operator
  namespace: openshift-nmstate
spec:
  channel: stable
  name: kubernetes-nmstate-operator
  source: redhat-operators
  sourceNamespace: openshift-marketplace
EOF
```

The namespace, operator group and subscription are created.

## Step 2: Wait for the NMState Operator

The loop checks every 10 seconds and ends when the operator's CSV phase is `Succeeded`.

```bash
until oc get csv -n openshift-nmstate -o jsonpath='{.items[?(@.spec.displayName=="Kubernetes NMState Operator")].status.phase}' 2>/dev/null | grep -q Succeeded; do
  sleep 10
done
```

The command returns when the operator is installed.

## Step 3: Create the NMState resource

The NMState resource tells the operator to roll out the `nmstate-handler` daemon set, the component that applies network settings on each node.

```bash
cat << 'EOF' | oc apply -f -
apiVersion: nmstate.io/v1
kind: NMState
metadata:
  name: nmstate
EOF
```

The resource `nmstate` exists.

## Step 4: Wait for the handler on every node

```bash
oc rollout status -n openshift-nmstate daemonset/nmstate-handler --timeout=10m
```

The command ends when the daemon set is ready on every node. It waits up to 10 minutes.

## Step 5: Create the OpenShift Virtualization Operator subscription

The command creates the namespace `openshift-cnv`, an operator group and a subscription to `kubevirt-hyperconverged` on the `stable` channel.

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

The namespace, operator group and subscription are created.

## Step 6: Wait for the operator to install

`-w` keeps the command running and prints each change to the CSV list.

```bash
oc get csv -n openshift-cnv -w
```

Stop it with Ctrl+C when the CSV phase is `Succeeded`.

## Step 7: Deploy the HyperConverged resource

The resource turns on OpenShift Virtualization with eviction and live migration settings. The section "Eviction and live migration settings" explains each value.

```bash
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

`enableCommonBootImageImport: true` imports the common boot images. The resource `kubevirt-hyperconverged` is created.

## Step 8: Verify the deployment

```bash
oc get hyperconverged -n openshift-cnv
oc get pods -n openshift-cnv
```

The first command lists `kubevirt-hyperconverged`. The second lists the OpenShift Virtualization pods. Run it again until they are running.

## Step 9: Make the virtualization storage class the default

The commands disable the VPC Block CSI Driver add-on (chapter 12 did this already), clear the default mark on every storage class, set the mark on the virtualization class, and list the defaults.

```bash
ibmcloud oc cluster addon disable vpc-block-csi-driver -c $CLUSTER_NAME -f

oc get sc -o name | xargs -I {} oc patch {} -p '{"metadata":{"annotations":{"storageclass.kubernetes.io/is-default-class":"false"}}}'

oc patch sc ocs-storagecluster-ceph-rbd-virtualization -p '{"metadata":{"annotations":{"storageclass.kubernetes.io/is-default-class":"true"}}}'

oc get sc | grep default
```

The output shows one default class:

```text
ocs-storagecluster-ceph-rbd-virtualization (default)   openshift-storage.rbd.csi.ceph.com   Delete   Immediate   true   ...
```

## Eviction and live migration settings

The HyperConverged resource sets these values for VM eviction during node maintenance.

| Setting | Value | What it does |
|---|---|---|
| `evictionStrategy` | `LiveMigrate` | VMs live migrate during a node drain instead of shutting down. |
| `completionTimeoutPerGiB` | `800` | Seconds allowed per GiB of VM memory during a migration. |
| `parallelMigrationsPerCluster` | `5` | The most migrations at once in the cluster. |
| `parallelOutboundMigrationsPerNode` | `2` | The most migrations at once that leave one node. |
| `progressTimeout` | `150` | Seconds without progress before a migration counts as failed. |
| `bandwidthPerMigration` | `0Mi` | No bandwidth limit: a migration uses all available bandwidth. |
| `disableFreePageReporting` | `false` | Allows memory optimization. |

With `evictionStrategy: LiveMigrate`, VMs migrate to other nodes automatically when you drain a node for maintenance (`oc adm drain`), apply cluster updates or scale down worker pools.

## Next steps

Go on to [Configure dual-NIC networking for VMs](16-configure-dual-nic-networking-for-vms.md). To create a VM now, see [Create and manage OpenShift Virtualization VMs with virtctl](../common/create-and-manage-a-vm-with-virtctl.md). To migrate VMs from VMware, see [Install the Migration Toolkit for Virtualization](17-install-the-migration-toolkit-for-virtualization.md).

## Where these come from

- [Red Hat OpenShift Virtualization documentation](https://docs.redhat.com/en/documentation/openshift_container_platform/4.20/html/virtualization/index)
- [VNI management for OpenShift Virtualization](https://cloud.ibm.com/docs/openshift?topic=openshift-vni-virtualization)
