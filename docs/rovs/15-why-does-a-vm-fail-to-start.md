# Why does a VM fail to start on my ROVS cluster?

A VM does not start when ODF is not Ready, the virtualization storage class is missing or no node has free resources. Three commands check each cause.

![A VM needs three things to start: a ready ODF StorageCluster, the ocs-storagecluster-ceph-rbd-virtualization storage class for its disk, and a node with free CPU and memory.](images/15-why-does-a-vm-fail-to-start.drawio.svg)

[Download the editable diagram](images/15-why-does-a-vm-fail-to-start.drawio.svg) to open it in draw.io. Bold labels are what a VM needs to start. The numbers in the diagram match this key:

1. ODF must be ready: `oc get storagecluster` shows `Ready`.
2. The VM storage class must exist: `oc get sc | grep virtualization`.
3. A node must have free CPU and memory that the VM can use.

## What's happening

A VM does not reach the `Running` phase after you start it.

## Why it's happening

A VM needs a working ODF StorageCluster, the `ocs-storagecluster-ceph-rbd-virtualization` storage class for its disk and enough free CPU and memory on a node. A missing piece in any of the three stops the VM.

## How to fix it

1. Check that ODF is ready:

   ```bash
   oc get storagecluster -n openshift-storage
   ```

2. Check that the VM storage class exists:

   ```bash
   oc get sc | grep virtualization
   ```

3. Check the resources that the nodes can allocate:

   ```bash
   oc describe nodes | grep -A5 Allocatable
   ```

Related: [Create and manage OpenShift Virtualization VMs with virtctl](../common/create-and-manage-a-vm-with-virtctl.md), [Troubleshooting storage](https://cloud.ibm.com/docs/openshift?topic=openshift-debug_storage).

## Where these come from

- [Troubleshooting storage](https://cloud.ibm.com/docs/openshift?topic=openshift-debug_storage)
- [OpenShift Virtualization Service overview](https://cloud.ibm.com/docs/openshift?topic=openshift-rovs-overview)
