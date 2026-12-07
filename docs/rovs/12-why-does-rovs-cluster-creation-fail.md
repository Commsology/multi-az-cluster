# Why does ROVS cluster creation fail in the console?

Cluster creation fails when the selected zones have no bare metal capacity. Check capacity in each zone and try another zone in the same region.

![Cluster creation in the console. You choose Create. A zone without capacity has no server of your flavor and creation fails. A zone with capacity has one, and creating the cluster again with that zone succeeds.](images/12-why-does-rovs-cluster-creation-fail.drawio.svg)

[Download the editable diagram](images/12-why-does-rovs-cluster-creation-fail.drawio.svg) to open it in draw.io. Bold labels are what happens when you create a cluster. The numbers in the diagram match this key:

1. You choose **Create** on the ROVS create page.
2. A selected zone has no available server of your flavor, so provisioning does not complete.
3. A zone that has capacity. Check with `ibmcloud is bare-metal-server-profiles`, then create the cluster again with it.

## What's happening

You click **Create** on the ROVS create page, and provisioning does not complete.

## Why it's happening

Bare metal capacity is not guaranteed in every zone. A zone can have no available server of the flavor that you selected.

## How to fix it

1. List the VPC bare metal profiles. The command writes a flavor name with hyphens: the flavor `bx2d.metal.96x384` is the profile `bx2d-metal-96x384`.

   ```bash
   ibmcloud is bare-metal-server-profiles
   ```

2. Find the row of your flavor. The `Available capacity in zones` column lists the zones that have a free server of it now. Select a zone from that column. If your selected zone is not in it, that is the cause of the failure.
3. Check that the flavor has the `openshift-vs` tag. Replace `<flavor>` with the flavor name with dots and `<zone>` with the zone you selected:

   ```bash
   ibmcloud ks flavor get --flavor <flavor> --zone <zone> --provider vpc-gen2
   ```

4. Create the cluster again with the zone that has capacity. [Create a ROVS cluster in the console](04-create-a-rovs-cluster-in-the-console.md) gives the steps.
5. If capacity stays unavailable in every zone, contact [IBM Cloud Support](https://cloud.ibm.com/docs/get-support).

Related: [Troubleshooting clusters](https://cloud.ibm.com/docs/openshift?topic=openshift-debug_clusters).

## Where these come from

- [Creating a ROVS cluster](https://cloud.ibm.com/docs/openshift?topic=openshift-rovs-cluster-create)
- [IBM Cloud bare metal worker flavors](https://cloud.ibm.com/docs/openshift?topic=openshift-vpc-flavors)
- [Troubleshooting clusters](https://cloud.ibm.com/docs/openshift?topic=openshift-debug_clusters)
