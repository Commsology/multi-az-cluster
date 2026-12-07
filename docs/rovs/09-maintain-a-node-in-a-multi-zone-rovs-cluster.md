# Maintain a node in a multi-zone ROVS cluster safely

Drain a bare metal node so its VMs live-migrate to other nodes in the same zone, do the maintenance, and return the node to service.

Use this before a node reload, a node replacement or a firmware update. By the end of this tutorial you will have:

- drained a node, or put it into maintenance with the Node Maintenance operator;
- seen its VMs live-migrate to other nodes in the same zone;
- returned the node to service.

![Node maintenance in one zone: a drain or NodeMaintenance object puts a node into maintenance, its VMs live-migrate to other worker nodes in the same zone, and the node returns to service after the maintenance.](images/09-maintain-a-node-in-a-multi-zone-rovs-cluster.drawio.svg)

[Download the editable diagram](images/09-maintain-a-node-in-a-multi-zone-rovs-cluster.drawio.svg) to open it in draw.io. Bold labels are the four stages of node maintenance. The numbers in the diagram match this key:

1. Step 1: put the node into maintenance with a drain or a `NodeMaintenance` object.
2. The node under maintenance accepts no new VMs.
3. Step 2: its VMs live-migrate to other nodes in the same zone.
4. Step 4: return the node to service.

## Before you begin

- A multi-zone ROVS cluster runs, with at least two worker nodes in the zone of the node you maintain. With 3 workers per zone, IBM's minimum for high availability, two remain while you drain one. [Understand multi-zone failure and live migration](08-understand-multi-zone-failure-and-live-migration.md) explains why.
- If the zone has only one worker node, shut down the VMs on that node before you drain it. There is no other node in the zone to migrate them to.
- `<node-name>` is the node to maintain. `oc get nodes` lists the names.

## Terms used in this tutorial

- **Drain:** evict the pods and VMs from a node and stop new ones from being scheduled on it.
- **Cordon and uncordon:** `cordon` marks a node unschedulable. `uncordon` makes it schedulable again.
- **NodeMaintenance:** the custom resource of the Node Maintenance operator, which ROVS installs. Creating one puts the node into maintenance. Deleting it ends the maintenance.
- **Live migration:** a running VM moves to another node with no shutdown. On ROVS it stays in the same zone.

## Step 1: Put the node into maintenance

Choose one of the two ways.

To drain the node with `oc`, run this command. VMs live-migrate to other nodes in the same zone.

```bash
oc adm drain <node-name> --delete-emptydir-data --ignore-daemonsets --force
```

`--delete-emptydir-data` allows pods that use temporary `emptyDir` volumes to be removed. `--ignore-daemonsets` skips pods that a DaemonSet recreates. `--force` removes pods that no controller manages.

To use the Node Maintenance operator instead, create a `NodeMaintenance` object:

```bash
cat <<EOF | oc apply -f -
apiVersion: nodemaintenance.medik8s.io/v1beta1
kind: NodeMaintenance
metadata:
  name: <node-name>-maintenance
spec:
  nodeName: <node-name>
  reason: "Scheduled hardware maintenance"
EOF
```

`reason` is free text that is stored with the object.

## Step 2: Check where the VMs went

```bash
oc get vmi -A -o wide
```

The `NODE` column of each VM instance shows a node other than `<node-name>`, in the same zone. [Verify the zone layout](../common/verify-the-zone-layout.md) shows how to read the zone of a node.

## Step 3: Do the maintenance

Reload, replace or update the node. [Update the openshift-virtualization add-on](06-update-the-openshift-virtualization-add-on.md) explains why a worker reload keeps its ODF disks and a replace does not.

## Step 4: Return the node to service

If you drained the node, make it schedulable again:

```bash
oc adm uncordon <node-name>
```

If you used the Node Maintenance operator, delete the object:

```bash
oc delete nodemaintenance <node-name>-maintenance
```

Run `oc get nodes`. The node is `Ready` and no longer `SchedulingDisabled`.

## Next steps

To add capacity in a zone, see [Add bare metal workers to a ROKS-V or ROVS cluster](../common/add-bare-metal-workers-to-a-cluster.md). For problems after a zone failure, see [Why do VMs not restart after a zone failure?](18-why-vms-do-not-restart-after-a-zone-failure.md).

## Where these come from

- [Managing ROVS clusters](https://cloud.ibm.com/docs/openshift?topic=openshift-rovs-manage)
