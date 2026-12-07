# Remove a bare metal worker from a ROKS-V or ROVS cluster

Remove a bare metal worker without losing ODF data. A node without OSDs leaves at once. A node with OSDs leaves after Ceph rebalances.

By the end of this tutorial you will have:

- a check that tells you whether the worker holds OSDs;
- the worker removed, either by resizing the pool or with `worker rm`;
- for a worker with OSDs, its OSDs marked out and their data rebalanced before the removal;
- a check that the node is gone and ODF is healthy.

This chapter removes a resource, so it has no diagram. [Add bare metal workers to a ROKS-V or ROVS cluster](add-bare-metal-workers-to-a-cluster.md) covers the reverse. The commands use the ROKS-V variables from `ocp-virt.env`. On ROVS, use `ibmcloud ks` and your own cluster name.

![A worker that holds OSDs has them marked out so that Ceph copies their data to the OSDs of the remaining workers. The IBM Cloud worker pool then removes the worker with ibmcloud oc worker rm.](images/remove-a-bare-metal-worker-from-a-cluster.drawio.svg)

[Download the editable diagram](images/remove-a-bare-metal-worker-from-a-cluster.drawio.svg) to open it in draw.io. The bold label is the removal itself. Steps 1 to 5 prepare it and step 7 checks the result.

1. The removal of the worker from the IBM Cloud worker pool (step 6).

## Before you begin

- The cluster is running, and you are logged in with `ibmcloud` and `oc`.
- On ROKS-V, run `source ocp-virt.env`.
- You know the worker you want to remove. `ibmcloud oc workers --cluster $CLUSTER_NAME` lists the workers with their IDs.
- The Ceph tools pod (label `app=rook-ceph-tools`) is running.

## Terms used in this tutorial

- **OSD:** an object storage daemon, the Ceph process that manages one drive. Data lives on OSDs.
- **Bound and Available PV:** a `localblock` volume is `Bound` when an OSD uses it and `Available` when no OSD uses it.
- **Marking an OSD out:** telling Ceph to stop storing data on the OSD. Ceph copies the data to other OSDs. This is a rebalance.
- **Rebalancing:** Ceph's recovery and backfill work, which restores three copies of each object on the remaining OSDs.

## Step 1: Find out whether the worker has OSDs

A node is safe to remove if it has no OSDs. This happens when it joined an existing rack and its drives were not used. Its drives then show as `Available` volumes, not `Bound`.

```bash
oc get pv | grep localblock | grep Available
oc get pv | grep localblock | grep Bound
```

`Available` volumes are unused and safe to remove. `Bound` volumes hold OSDs. Removing a node with OSDs needs planning to avoid data loss. Go to step 3 for such a node.

## Step 2: Remove a worker that has no OSDs

Pick the newest node by its age in the worker list. You can resize the pool to a smaller size per zone, or remove one worker by ID. The example resizes a pool of four to three workers. The unused volumes of the node are cleaned up automatically.

```bash
ibmcloud oc workers --cluster $CLUSTER_NAME

ibmcloud oc worker-pool resize \
  --cluster $CLUSTER_NAME \
  --worker-pool default \
  --size-per-zone 3

ibmcloud oc worker rm --cluster $CLUSTER_NAME --worker <worker-id>

watch "ibmcloud oc workers --cluster $CLUSTER_NAME"
```

Use either `worker-pool resize` or `worker rm`, not both. `<worker-id>` is the worker ID from the list. The worker list loses the node. Then go to step 7.

## Step 3: Check the node before you remove a node with OSDs

Removing a node that has active OSDs needs careful planning. First find the OSDs on the node, check Ceph's health and check that the rest of the cluster has room for the data. Replace `NODE_NAME` with the node's name.

```bash
NODE_NAME="kube-...-default-000001d7"
oc get pods -n openshift-storage -l app=rook-ceph-osd -o wide | grep $NODE_NAME

TOOLS_POD=$(oc get pods -n openshift-storage -l app=rook-ceph-tools -o name | head -1)
oc -n openshift-storage exec -it $TOOLS_POD -- ceph status

oc -n openshift-storage exec -it $TOOLS_POD -- ceph osd df tree
```

The first command lists the OSD pods on the node. `ceph status` must report `HEALTH_OK`. `ceph osd df tree` shows each OSD's usage, so you can check that the other OSDs can hold the data of the node.

## Step 4: Mark the node's OSDs out

Marking an OSD out starts the rebalance. Find the OSDs of the node in the OSD tree, then mark each one out. Replace `X` with the OSD number.

```bash
oc -n openshift-storage exec -it $TOOLS_POD -- ceph osd tree | grep $NODE_NAME

oc -n openshift-storage exec -it $TOOLS_POD -- ceph osd out osd.X
```

Run the second command once for each OSD on the node.

## Step 5: Wait for the rebalance to finish

```bash
watch "oc -n openshift-storage exec -it $TOOLS_POD -- ceph status"
```

Wait until the recovery and backfill work is complete. Then Ceph holds all its data without the node's OSDs.

## Step 6: Remove the node

```bash
ibmcloud oc worker rm --cluster $CLUSTER_NAME --worker <worker-id>
```

The worker is removed from the cluster.

## Step 7: Verify the removal

Confirm that the node is gone, that ODF is healthy and that Ceph is healthy. The removed node's volumes disappear from the `localblock` list.

```bash
oc get nodes

oc get storagecluster -n openshift-storage

TOOLS_POD=$(oc get pods -n openshift-storage -l app=rook-ceph-tools -o name | head -1)
oc -n openshift-storage exec -it $TOOLS_POD -- ceph status

oc get pv | grep localblock
```

`oc get nodes` no longer lists the node. The StorageCluster is ready, and `ceph status` shows the cluster health.

## Next steps

To add capacity again, use [Add bare metal workers to a ROKS-V or ROVS cluster](add-bare-metal-workers-to-a-cluster.md).

## Where these come from

- [IBM Cloud Kubernetes Service CLI reference](https://cloud.ibm.com/docs/containers?topic=containers-kubernetes-service-cli)
- [Red Hat OpenShift Data Foundation documentation](https://docs.redhat.com/en/documentation/red_hat_openshift_data_foundation)
