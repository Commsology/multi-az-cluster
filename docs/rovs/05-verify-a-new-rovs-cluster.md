# Verify a new ROVS cluster, its operators and ODF storage

Check that a new ROVS cluster has Ready workers, a healthy openshift-virtualization add-on, a Ready ODF StorageCluster and the VM storage class.

Run these checks after the cluster reaches the `Normal` state with master status `Ready`. By the end of this tutorial you will have confirmed:

- the workers are `Ready` and the `oc` CLI reaches the cluster;
- the OpenShift Virtualization, NMState and Node Maintenance operators are installed;
- the add-on, the parent custom resource and ODF are healthy;
- the storage classes for VMs exist.

![The components that the nine steps check: the worker nodes, the three operators and their namespaces, the openshift-virtualization add-on and the ibm-openshift-virt-operator parent resource, and the ODF StorageCluster with its storage classes.](images/05-verify-a-new-rovs-cluster.drawio.svg)

[Download the editable diagram](images/05-verify-a-new-rovs-cluster.drawio.svg) to open it in draw.io. All labels are components that the cluster installed in [Create a ROVS cluster in the console](04-create-a-rovs-cluster-in-the-console.md). The bold numbers mark what each step checks: 1 the workers (step 1), 2 the OpenShift Virtualization operator (steps 2 to 4), 3 the add-on and its parent resource (steps 5 and 6), 4 ODF and its storage classes (steps 7 and 8), 5 NMState and Node Maintenance (step 9).

## Before you begin

- The cluster from [Create a ROVS cluster in the console](04-create-a-rovs-cluster-in-the-console.md) is in the `Normal` state with master status `Ready`.
- The `ibmcloud` CLI, the `ks` plug-in and `oc` are installed, as in [Check regions, flavors and prerequisites](02-check-regions-flavors-and-prerequisites.md).
- `<cluster-name>` is the name you gave the cluster. Replace it in each command.

## Terms used in this tutorial

- **CSV (ClusterServiceVersion):** the object that records an installed operator and its phase. `Succeeded` means the operator installed.
- **HyperConverged CR:** the custom resource through which the OpenShift Virtualization operator manages KubeVirt.
- **StorageCluster:** the ODF custom resource that describes the storage cluster. Its phase is `Ready` when storage works.
- **Storage class:** the template that Kubernetes uses to create volumes.
- **Parent operator CR:** the `ibmopenshiftvirtualizations.openshiftvirt.ibm.io` object in `ibm-openshift-virt-operator`. It drives the add-on.

## Step 1: Connect to the cluster and list the nodes

The first command writes the cluster's connection details into your kubeconfig, using the admin credentials. The second lists the nodes.

```bash
ibmcloud ks cluster config --cluster <cluster-name> --admin
oc get nodes
```

All the bare metal workers are listed in the `Ready` state, running RHCOS.

## Step 2: Check the OpenShift Virtualization operator

List the ClusterServiceVersions in the `openshift-cnv` namespace.

```bash
oc get csv -n openshift-cnv
```

The `kubevirt-hyperconverged-operator` row has `PHASE` `Succeeded`.

## Step 3: Check the HyperConverged resource

The HyperConverged resource is the top-level object of the virtualization stack.

```bash
oc get hyperconverged -n openshift-cnv
```

The resource shows `PHASE` `Deployed`.

## Step 4: Check the virtualization pods

```bash
oc get pods -n openshift-cnv
```

Every pod is `Running` or `Completed`.

## Step 5: Check the add-on

List the add-ons of the cluster.

```bash
ibmcloud ks cluster addon ls --cluster <cluster-name>
```

The output includes these two rows, each with health state `normal` and a status that starts with `Addon Ready.`:

```text
Name                       Version   Health State   Health Status
openshift-virtualization   4.21      normal         Addon Ready. ...
ibm-storage-operator       1.0       normal         Addon Ready. ...
```

## Step 6: Check the parent operator resource

The add-on keeps a parent custom resource in its own namespace.

```bash
oc get ibmopenshiftvirtualizations.openshiftvirt.ibm.io -n ibm-openshift-virt-operator
```

The command lists the parent resource. Add `-o yaml` to read its full status.

## Step 7: Check ODF

The StorageCluster is the ODF object. Its phase tells you whether storage works.

```bash
oc get storagecluster -n openshift-storage
```

The StorageCluster is in the `Ready` phase.

## Step 8: List the storage classes

```bash
oc get sc | grep ocs
```

The list includes these classes:

| Storage class | Purpose |
|---------------|---------|
| `ocs-storagecluster-ceph-rbd-virtualization` | VM disks. Use it for every VM. |
| `ocs-storagecluster-ceph-rbd` | General RWO block storage |
| `ocs-storagecluster-cephfs` | Shared RWX file storage |
| `openshift-storage.noobaa.io` | S3-compatible object storage |

[Choose an ODF storage class for VMs](../common/choose-an-odf-storage-class-for-vms.md) explains why VM disks use the virtualization class.

## Step 9: Check NMState and Node Maintenance

```bash
oc get csv -n openshift-nmstate
oc get csv -n openshift-operators | grep node-maintenance
```

Both operators show `PHASE` `Succeeded`.

## Next steps

Next, [check the zone layout](../common/verify-the-zone-layout.md) to confirm that workers and ODF failure domains span the zones. Then [create your first VM](../common/create-and-manage-a-vm-with-virtctl.md). If a check fails, see [Why is the virtualization add-on of my cluster not ready?](14-why-is-the-add-on-not-ready.md).

## Where these come from

- [Managing ROVS clusters](https://cloud.ibm.com/docs/openshift?topic=openshift-rovs-manage)
- [Managing the openshift-virtualization add-on](https://cloud.ibm.com/docs/openshift?topic=openshift-rovs-addon-virtualization)
