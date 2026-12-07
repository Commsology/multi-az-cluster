# Check the zone layout of an OpenShift Virtualization cluster

Check that the workers of a multi-zone cluster sit in different zones, that ODF spreads its data across them, and in which zone each VM runs.

By the end of this tutorial you will have:

- a list of the worker nodes with the zone of each one;
- the failure domain that ODF uses, and the OSDs listed under each zone;
- the health of the ODF storage cluster and of the virtualization components;
- the zone that hosts a given VM.

The same checks apply to both products. Where a command differs between ROVS (the managed service) and ROKS-V (the self-managed path), the step says so.

![Three zones each hold a node and its OSDs. The checks list the nodes with their zones, the failure domain of the StorageCluster, the OSDs under each zone, the HyperConverged health and the zone of one VM.](images/verify-the-zone-layout.drawio.svg)

[Download the editable diagram](images/verify-the-zone-layout.drawio.svg) to open it in draw.io. Bold labels with a number are the objects that a step checks. The checks change nothing.

1. The nodes with their zone labels (step 1).
2. The StorageCluster failure domain (step 2).
3. The OSDs under each zone (step 3).
4. The HyperConverged health (step 4).
5. The zone of a VM (step 5).

## Before you begin

- A multi-zone cluster exists and you are signed in to it with `oc`. On ROVS, [Verify a new ROVS cluster](../rovs/05-verify-a-new-rovs-cluster.md) covers the sign-in. On ROKS-V, the [multi-zone cluster chapter](../roksv/34-create-a-multi-zone-cluster-with-the-rest-api.md) ends with the sign-in.
- ODF is running. On ROKS-V, [Enable ODF with zone failure domains](../roksv/35-enable-odf-with-zone-failure-domains.md) did this. On ROVS, the `openshift-virtualization` add-on did it.
- The ODF Ceph tools pod is running in the `openshift-storage` namespace. Step 3 uses it.
- `<cluster-name>` is the name of your cluster. `<vm-name>` and `<namespace>` are the name and namespace of a VM, used in step 5.

## Terms used in this tutorial

- **Zone:** an availability zone, a separate data centre in an IBM Cloud region. A zone that fails does not take down the other zones.
- **Failure domain:** the unit that ODF keeps one copy of the data in. ODF writes three copies of the data. With a zone failure domain the three copies are in three different zones. With a rack failure domain they are in three racks, which can all be in one zone.
- **OSD:** an object storage daemon. Each OSD is a Ceph process that manages one NVMe drive.
- **Ceph tools pod:** a pod named `rook-ceph-tools` that runs the `ceph` command inside the cluster.
- **HyperConverged:** the custom resource that represents the OpenShift Virtualization installation. Its `Available` condition is `True` when the installation is healthy.
- **VMI:** a virtual machine instance, the running copy of a VM. It records the node that hosts it.
- **`topology.kubernetes.io/zone`:** the node label that holds the zone of a node.

## Step 1: List the nodes with their zones

List the nodes and add the zone label as a column. A cluster with one worker per zone shows three nodes, each in a different zone.

```bash
oc get nodes -L topology.kubernetes.io/zone
```

The output lists each node with its status, its role and its zone. A 3-zone cluster with one worker per zone shows these nodes:

```text
NAME                       STATUS   ROLES    ZONE
kube-...-default-000001    Ready    worker   us-south-1
kube-...-default-000002    Ready    worker   us-south-2
kube-...-default-000003    Ready    worker   us-south-3
```

If every node shows the same zone, the subnets chosen at cluster creation were all in one zone. On ROVS, [Why are all the nodes of my ROVS cluster in one zone?](../rovs/16-why-are-my-rovs-nodes-all-in-one-zone.md) gives the repair.

## Step 2: Read the failure domain that ODF uses

ODF picks its failure domain from the node labels at the time the storage cluster is created. Read it from the storage cluster.

On either product:

```bash
oc get storagecluster ocs-storagecluster -n openshift-storage -o yaml | grep -A3 failureDomain
```

On ROVS, the status field gives the value alone:

```bash
oc get storagecluster ocs-storagecluster -n openshift-storage \
  -o jsonpath='{.status.failureDomain}{"\n"}'
```

The value is `zone`. If it is `rack`, ODF was started before the nodes were in different zones. On ROVS, correcting the failure domain after the first deployment needs an IBM Cloud support case. [Why does ODF use the rack failure domain instead of zone?](../rovs/17-why-does-odf-use-the-rack-failure-domain.md) explains it.

## Step 3: List the OSDs under each zone

The `ceph osd tree` command shows the Ceph hierarchy. In a zone failure domain, each zone holds the OSDs of its nodes.

```bash
TOOLS_POD=$(oc get pods -n openshift-storage -l app=rook-ceph-tools -o name | head -1)
oc -n openshift-storage exec -it "$TOOLS_POD" -- ceph osd tree
```

On a 3-zone cluster that has eight OSDs per node, the output lists the zones `us-south-1`, `us-south-2` and `us-south-3` under `root default`. Each zone lists the host of its node and that host's OSDs (`osd.0` to `osd.7` under `us-south-1`, `osd.8` onward under `us-south-2`, `osd.16` onward under `us-south-3`). The class of each OSD is `nvme` and its weight is 2.91.

## Step 4: Check the storage and virtualization health

Check that the storage cluster is `Ready` and that the virtualization components are healthy.

```bash
oc get storagecluster -n openshift-storage
```

The `PHASE` column shows `Ready`.

On ROKS-V, check the operator and the HyperConverged resource:

```bash
oc get csv -n openshift-cnv
oc get hyperconverged -n openshift-cnv
```

On ROVS, check the add-on, then the HyperConverged resource:

```bash
ibmcloud ks cluster addon ls --cluster <cluster-name>
oc get hyperconverged kubevirt-hyperconverged -n openshift-cnv \
  -o jsonpath='{.status.conditions[?(@.type=="Available")].status}{"\n"}'
```

The second ROVS command prints `True`. The add-on is listed as healthy in the first.

## Step 5: Find the zone of a VM

Read the node that hosts the VM, then read the zone label of that node. A running VM has a VMI; the VMI records the node.

```bash
oc get vmi -A -o wide
oc get vmi <vm-name> -n <namespace> -o jsonpath='{.status.nodeName}' | xargs oc get node -L topology.kubernetes.io/zone
```

The first command lists every VMI with its node. The second prints one row: the node that hosts `<vm-name>` and its zone.

## Next steps

- [Create and manage OpenShift Virtualization VMs with virtctl](create-and-manage-a-vm-with-virtctl.md) creates a VM to place.
- [Why do VMs not restart after a zone failure on ROVS?](../rovs/18-why-vms-do-not-restart-after-a-zone-failure.md) covers VMs that stay in `Unknown` or `Terminating` after a zone is lost.
- [Add bare metal workers to a ROKS-V or ROVS cluster](add-bare-metal-workers-to-a-cluster.md) adds nodes. Add the same number of workers to each zone, because the capacity of ODF is limited by the zone with the fewest nodes.

## Where these come from

- [IBM Cloud: deploying ODF on VPC clusters](https://cloud.ibm.com/docs/openshift?topic=openshift-deploy-odf-vpc)
- [Red Hat OpenShift Virtualization documentation](https://docs.redhat.com/en/documentation/openshift_container_platform/4.20/html/virtualization/index)
