# Why are all the nodes of my ROVS cluster in one zone?

Every node shows the same zone label because the subnets chosen at creation were all in one zone. Add the missing zones with `ibmcloud ks zone add vpc-gen2`.

![A cluster whose workers are all in zone 1. The ibmcloud ks zone add vpc-gen2 command adds zone 2 and zone 3, each with its own workers.](images/16-why-are-my-rovs-nodes-all-in-one-zone.drawio.svg)

[Download the editable diagram](images/16-why-are-my-rovs-nodes-all-in-one-zone.drawio.svg) to open it in draw.io. Bold labels are the zones that you add. Grey labels are the existing workers. The numbers in the diagram match this key:

1. Zone 1: the existing workers. All nodes are in this zone after cluster creation.
2. Zone 2: added with the `zone add vpc-gen2` command, one subnet and workers in the pool.
3. Zone 3: added the same way.

## What's happening

After cluster creation, `oc get nodes -L topology.kubernetes.io/zone` shows the same zone for every node.

## Why it's happening

The subnets that you assigned during cluster creation are all in the same zone.

## How to fix it

1. Add each missing zone and its subnet to the worker pool. [Add bare metal workers to a ROKS-V or ROVS cluster](../common/add-bare-metal-workers-to-a-cluster.md) has the full procedure and the checks. The command is:

   ```bash
   ibmcloud ks zone add vpc-gen2 \
     --cluster <cluster-name> \
     --zone <zone> \
     --subnet-id <subnet-id> \
     --worker-pool <pool-name>
   ```

2. Read the zone of each node again:

   ```bash
   oc get nodes -L topology.kubernetes.io/zone
   ```

If ODF was deployed while all nodes were in one zone, also read [Why does ODF use the rack failure domain instead of zone?](17-why-does-odf-use-the-rack-failure-domain.md).

## Where these come from

- [Creating a ROVS cluster](https://cloud.ibm.com/docs/openshift?topic=openshift-rovs-cluster-create)
- [VPC subnet planning](https://cloud.ibm.com/docs/openshift?topic=openshift-vpc-subnets)
