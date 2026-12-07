# Understand multi-zone failure and live migration on ROVS

A multi-zone ROVS cluster survives the loss of a zone by restarting VMs in the other zones. Live migration works only between nodes in the same zone.

This page explains what each kind of failure does to the control plane, ODF storage and VMs. It has no steps.

![A region with three zones. In zone 1 a VM live-migrates from node A to node B. Zone 3 fails and its VM restarts on node C in zone 2 after the node timeout. ODF keeps two of three copies in the surviving zones.](images/08-understand-multi-zone-failure-and-live-migration.drawio.svg)

[Download the editable diagram](images/08-understand-multi-zone-failure-and-live-migration.drawio.svg) to open it in draw.io. Bold labels are what a node drain and a zone failure do. Grey is the node in the failed zone. The numbers in the diagram match this key:

1. A node drain: the VM live-migrates to another node in the same zone.
2. A zone failure: the VM cannot live-migrate. It restarts on a node in a surviving zone after the node timeout of about 5 minutes.
3. ODF keeps two of its three copies in the surviving zones, so storage stays available.

## Terms used in this page

- **Live migration:** moving a running VM to another node with no shutdown.
- **Eviction strategy:** the VM setting that says what happens to a VM when its node drains. ROVS applies `LiveMigrate` automatically.
- **Node timeout:** the time, about 5 minutes by default, after which Kubernetes marks an unreachable node `NotReady`. The VM controller reschedules VMs after it.
- **Drain:** removing the workloads from a node, for example before maintenance.
- **3-way replication:** ODF keeps three copies of each piece of data, one in each zone.
- **Control plane (master):** the Kubernetes API and controllers. IBM Cloud manages it.

## What multi-zone protects against

### Zone failure

A zone fails when its data centre has an outage, a network partition or a zone-level hardware failure. Then:

- **The control plane keeps operating.** IBM Cloud manages ROVS masters with built-in multi-zone redundancy.
- **ODF storage stays available.** Ceph survives the loss of one zone's OSDs. With 3-way replication, two copies remain in the surviving zones.
- **VMs on the failed zone's nodes restart elsewhere.** The VM controller reschedules them on surviving nodes in other zones once the node failures are detected, typically within 5 minutes by the node timeout.

### Node failure within a zone

When one bare metal node fails:

- VMs on that node are rescheduled to other nodes in the same zone or in other zones, depending on the available capacity.
- ODF keeps operating. Ceph redistributes data across the surviving OSDs and starts to rebalance.

## Where live migration stops

Live migration is limited to nodes in the same availability zone. Moving a VM to a node in another zone needs the VM to be shut down first.

| Scenario | Behaviour |
|----------|-----------|
| Node drain within a zone (maintenance) | The VM live-migrates to another node in the same zone |
| Zone failure (all nodes in a zone go down) | VMs cannot live-migrate. They restart on surviving nodes after the node timeout |
| Moving a VM from zone A to zone B on purpose | Shut the VM down, move its PVC, restart it in the target zone |
| Cross-zone DR failover | Needs OpenShift Virtualization DR tooling (ACM and ODF mirroring), not standard live migration |

ROVS applies the `LiveMigrate` eviction strategy automatically. It lets VMs migrate when a node drains, but only within the zone of the VM's node. When a whole zone fails, the strategy falls back to restarting the VM in another zone after the node timeout.

Multi-zone HA protects against the loss of a zone by restarting VMs elsewhere, not by live-migrating them. A zone failure causes a VM restart, which is seconds to minutes of downtime, not a zero-downtime migration. Plan application availability targets on that basis.

## Next steps

To drain a node for maintenance, see [Maintain a node in a multi-zone ROVS cluster](09-maintain-a-node-in-a-multi-zone-rovs-cluster.md). To check that your cluster spans the zones, see [Verify the zone layout](../common/verify-the-zone-layout.md). If VMs do not restart after a zone failure, see [Why do VMs not restart after a zone failure?](18-why-vms-do-not-restart-after-a-zone-failure.md).

## Where these come from

- [ROVS limitations](https://cloud.ibm.com/docs/openshift?topic=openshift-rovs-limitations)
- [IBM Cloud OpenShift Virtualization Service documentation](https://cloud.ibm.com/docs/openshift?topic=openshift-openshift-virtualization-service)
