# Monitor the health of a ROVS cluster with ibmcloud and oc

Read the health of a ROVS cluster, its OpenShift Virtualization operator, ODF storage and Ceph capacity, and list its VMs, with five ibmcloud and oc commands.

Run these checks at any time after the cluster is created. By the end of this tutorial you will have read:

- the overall cluster status;
- the health of the HyperConverged resource and the ODF StorageCluster;
- the Ceph capacity;
- the list of VMs in all namespaces.

![The five health checks of a ROVS cluster. You run ibmcloud and oc commands that read the cluster state, the HyperConverged resource, the ODF StorageCluster, the Ceph capacity and the list of VMs.](images/07-monitor-a-rovs-cluster.drawio.svg)

[Download the editable diagram](images/07-monitor-a-rovs-cluster.drawio.svg) to open it in draw.io. Bold labels are what each step reads. The numbers in the diagram match this key:

1. Step 1: the cluster state and master status, with `ibmcloud ks cluster get`.
2. Step 2: the HyperConverged resource, with `Deployed` as the healthy phase.
3. Step 3: the ODF StorageCluster, with `Ready` as the healthy phase.
4. Step 4: the Ceph capacity that the CephCluster reports.
5. Step 5: the VMs in all namespaces.

## Before you begin

- A ROVS cluster is running and `oc` is connected to it. [Verify a new ROVS cluster](05-verify-a-new-rovs-cluster.md) shows how.
- `<cluster-name>` is the name of the cluster. Replace it in each command.

## Terms used in this tutorial

- **HyperConverged resource:** the custom resource through which the OpenShift Virtualization operator manages the virtualization stack.
- **StorageCluster:** the ODF custom resource that describes the storage cluster.
- **CephCluster:** the Rook custom resource that reports the state and capacity of the Ceph cluster under ODF.
- **VM:** a `VirtualMachine` object. `oc get vms` lists them.

## Step 1: Read the overall cluster status

```bash
ibmcloud ks cluster get --cluster <cluster-name>
```

The output shows the cluster state and the master status.

## Step 2: Read the virtualization operator health

```bash
oc get hyperconverged -n openshift-cnv
```

The HyperConverged resource is listed. A healthy one shows `PHASE` `Deployed`.

## Step 3: Read the ODF health

```bash
oc get storagecluster -n openshift-storage
```

A healthy StorageCluster is in the `Ready` phase.

## Step 4: Read the Ceph capacity

```bash
oc get cephcluster -n openshift-storage \
  -o jsonpath='{.items[0].status.ceph.capacity}'
```

The command prints the capacity that Ceph reports. [Choose an ODF storage class for VMs](../common/choose-an-odf-storage-class-for-vms.md) explains how the usable capacity is calculated.

## Step 5: List all VMs

```bash
oc get vms -A
```

The list shows every VM in every namespace, with its status.

## Next steps

To manage individual VMs, see [Create and manage OpenShift Virtualization VMs with virtctl](../common/create-and-manage-a-vm-with-virtctl.md). To add capacity, see [Add bare metal workers to a ROKS-V or ROVS cluster](../common/add-bare-metal-workers-to-a-cluster.md). For problems, see [Troubleshooting](index.md#troubleshoot-a-rovs-cluster).

## Where these come from

- [Managing ROVS clusters](https://cloud.ibm.com/docs/openshift?topic=openshift-rovs-manage)
