# OpenShift Virtualization Service (ROVS) on IBM Cloud

Read these chapters in order to plan, create, verify, run and troubleshoot a multi-zone OpenShift Virtualization Service (ROVS) cluster on IBM Cloud.

ROVS is the managed path. IBM installs and manages the virtualization operators and ODF storage through an always-on add-on. For the self-managed path, see the [ROKS-V guide](../roksv/index.md). [Understand OpenShift Virtualization Service](01-understand-openshift-virtualization-service.md) compares the two.

![The ROVS guide in five parts. Plan, build and operate follow in order. Troubleshoot pages help when a step fails. Reference pages hold the limits, namespaces and commands.](images/index.drawio.svg)

[Download the editable diagram](images/index.drawio.svg) to open it in draw.io. Bold labels are the five parts of this guide. The numbers in the diagram match this key:

1. Plan: understand ROVS, check regions and flavors, plan zones, subnets and workers.
2. Build: create the cluster, verify it, choose the storage class, create the first VM.
3. Operate: update the add-on, monitor, add workers, understand zone failure, maintain a node.
4. Troubleshoot: why creation fails, why the console does not open, and five more.
5. Reference: the limits of ROVS, and the namespaces and commands.

## Plan

1. [Understand OpenShift Virtualization Service on IBM Cloud](01-understand-openshift-virtualization-service.md): what ROVS contains and which settings are fixed.
2. [Check regions, flavors and prerequisites for a ROVS cluster](02-check-regions-flavors-and-prerequisites.md): regions, bare metal flavors, IAM roles, VPC rules and tools.
3. [Plan the zones, subnets and workers of a ROVS cluster](03-plan-the-zones-subnets-and-workers.md): three zones, one subnet per zone, nine workers for production.

## Build

4. [Create a ROVS cluster in the IBM Cloud console](04-create-a-rovs-cluster-in-the-console.md): the console walkthrough.
5. [Verify a new ROVS cluster, its operators and ODF storage](05-verify-a-new-rovs-cluster.md): nine checks.
6. [Check the zone layout](../common/verify-the-zone-layout.md): node zones, ODF failure domains and VM placement (shared with ROKS-V).
7. [Choose an ODF storage class for VMs](../common/choose-an-odf-storage-class-for-vms.md): the VM storage class and usable capacity (shared with ROKS-V).
8. [Create and manage OpenShift Virtualization VMs with virtctl](../common/create-and-manage-a-vm-with-virtctl.md): the first VM and VM lifecycle commands (shared with ROKS-V).

## Operate

9. [Update the openshift-virtualization add-on on a ROVS cluster](06-update-the-openshift-virtualization-add-on.md): master, workers, add-on.
10. [Monitor the health of a ROVS cluster with ibmcloud and oc](07-monitor-a-rovs-cluster.md)
11. [Add bare metal workers to a ROKS-V or ROVS cluster](../common/add-bare-metal-workers-to-a-cluster.md): resize a pool, add a zone, add a pool (shared with ROKS-V).
12. [Understand multi-zone failure and live migration on ROVS](08-understand-multi-zone-failure-and-live-migration.md): what a zone failure does and where live migration stops.
13. [Maintain a node in a multi-zone ROVS cluster](09-maintain-a-node-in-a-multi-zone-rovs-cluster.md): drain, maintain, return to service.

## Reference

- [Know the limits of ROVS and when to use ROKS-V instead](10-know-the-limits-of-rovs.md)
- [Look up ROVS namespaces, commands and IBM Cloud references](11-look-up-rovs-namespaces-and-commands.md)

## Troubleshoot a ROVS cluster

- [Why does ROVS cluster creation fail in the console?](12-why-does-rovs-cluster-creation-fail.md)
- [Why can't I open the console of a new ROVS cluster?](13-why-cant-i-open-the-openshift-console.md)
- [Why is the virtualization add-on of my cluster not ready?](14-why-is-the-add-on-not-ready.md)
- [Why does a VM fail to start on my ROVS cluster?](15-why-does-a-vm-fail-to-start.md)
- [Why are all the nodes of my ROVS cluster in one zone?](16-why-are-my-rovs-nodes-all-in-one-zone.md)
- [Why does ODF use the rack failure domain instead of zone?](17-why-does-odf-use-the-rack-failure-domain.md)
- [Why do VMs not restart after a zone failure on ROVS?](18-why-vms-do-not-restart-after-a-zone-failure.md)
