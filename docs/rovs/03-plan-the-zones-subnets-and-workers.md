# Plan the zones, subnets and workers of a ROVS cluster

A ROVS production cluster spans three zones with one subnet and at least three bare metal workers in each zone. This page gives the layout and the checks.

ROVS clusters are designed to be multi-zone from the start. A single zone failure then does not take down the cluster master, the ODF storage quorum or the VM workloads on nodes in the surviving zones. By the end of this page you will know:

- how many zones, subnets and workers to plan;
- which subnet ranges to avoid;
- how to check bare metal capacity in each zone before you create the cluster.

![A VPC in region us-south with three zones. Each zone has one subnet (10.10.10.0/24, 10.10.20.0/24, 10.10.30.0/24) and three bare metal workers. Together they form one ROVS cluster.](images/03-plan-the-zones-subnets-and-workers.drawio.svg)

[Download the editable diagram](images/03-plan-the-zones-subnets-and-workers.drawio.svg) to open it in draw.io. Bold labels are what this page plans. Callout 1 is one subnet per zone. Callout 2 is the workers in each zone. Callout 3 is the cluster that spans them.

## Terms used in this page

- **Zone:** an availability zone, a separate data centre inside an IBM Cloud region. A zone has its own power and network.
- **Worker pool:** a group of worker nodes with the same flavor. `size-per-zone` is the number of workers the pool has in each zone.
- **OSD:** a Ceph object storage daemon. ODF runs one OSD for each local NVMe drive.
- **3-way replication:** ODF's default. It stores three copies of each piece of data, one in each zone.
- **Quorum:** the majority of storage monitors that must stay reachable for Ceph to keep working.

## Plan three zones

The planned topology for a production cluster is:

- three availability zones in the region;
- at least three bare metal worker nodes in each zone;
- one VPC subnet in each zone, with 256 usable IP addresses.

[Check regions, flavors and prerequisites](02-check-regions-flavors-and-prerequisites.md) lists the five regions and their zones.

## Plan one subnet in each zone

Create one VPC subnet in each zone before you create the cluster. Each subnet meets these rules:

- **IP address count:** 256 addresses (a `/24` block) cover the bare metal nodes, the load balancer IPs and the pod secondary IPs.
- **Reserved ranges:** do not use `172.16.0.0/16`, `172.18.0.0/16`, `172.19.0.0/16` or `172.20.0.0/16`. IBM Cloud internal use and the OVN-Kubernetes pod and service CIDRs reserve them.
- **No deletion:** do not delete a subnet that is attached to your cluster. Deleting a subnet that the cluster uses can cause load balancer IP allocation failures and can prevent new load balancers from being created.

An example layout for `us-south`:

| Zone | Subnet CIDR | Usable IPs |
|------|-------------|------------|
| us-south-1 | 10.10.10.0/24 | 251 |
| us-south-2 | 10.10.20.0/24 | 251 |
| us-south-3 | 10.10.30.0/24 | 251 |

## Check bare metal capacity in each zone

ROVS requires bare metal flavors with the `openshift-vs` tag. Confirm that each target zone offers one. This command lists the bare metal flavors in a zone:

```bash
ibmcloud ks flavors --zone us-south-1 --provider vpc-gen2 | grep metal
```

This command shows the tags of one flavor. Replace `<flavor>` with a name from the first command:

```bash
ibmcloud ks flavor get --flavor <flavor> --zone us-south-1 --provider vpc-gen2
```

Look for a flavor with the `d` suffix, for example `bx2d.metal.96x384`. The suffix means the flavor has the local NVMe storage that ODF needs. The `openshift-vs` tag must appear in the output. Repeat both commands for each zone.

`ibmcloud ks flavors` shows whether a zone offers a flavor, not whether a server is free. To check capacity, list the VPC bare metal profiles:

```bash
ibmcloud is bare-metal-server-profiles
```

This command writes the same flavor with hyphens: the flavor `bx2d.metal.96x384` is the profile `bx2d-metal-96x384`. The `Offered in zones` column lists the zones where the profile exists. The `Available capacity in zones` column lists the zones that have a free server of it now. Your zone must appear in the second column.

## Size the worker pool

| Zone | Smallest layout (dev/test only) | High-availability minimum (IBM) |
|------|----------------------------------|--------------------|
| Zone 1 | 1 bare metal | 3 bare metal |
| Zone 2 | 1 bare metal | 3 bare metal |
| Zone 3 | 1 bare metal | 3 bare metal |
| **Total** | **3 nodes** | **9 nodes** |

IBM's documentation for creating a ROVS cluster gives the worker nodes per zone as "minimum 3 recommended for high availability" ([Creating an OpenShift Virtualization Service cluster](https://cloud.ibm.com/docs/openshift?topic=openshift-rovs-cluster-create)). The smallest layout of 1 worker per zone is not stated in IBM's documentation. ODF stores data with 3-way replication across zones. With one node in a zone, a single node failure leaves that zone with no local OSD capacity, and ODF redundancy falls. With three workers in each zone, ODF keeps quorum when a node in a zone fails.

Keep the worker count equal in all zones. Unequal zones reduce the usable ODF capacity to what the smallest zone provides. [Choose an ODF storage class for VMs](../common/choose-an-odf-storage-class-for-vms.md) gives the usable capacity formula and worked examples for 3 and 9 nodes.

## Next steps

Next, [create the cluster in the console](04-create-a-rovs-cluster-in-the-console.md). To change the zone count or worker count later, see [Add bare metal workers to a ROKS-V or ROVS cluster](../common/add-bare-metal-workers-to-a-cluster.md).

## Where these come from

- [IBM Cloud OpenShift Virtualization Service documentation](https://cloud.ibm.com/docs/openshift?topic=openshift-openshift-virtualization-service)
- [VPC subnet planning](https://cloud.ibm.com/docs/openshift?topic=openshift-vpc-subnets)
- [IBM Cloud bare metal worker flavors](https://cloud.ibm.com/docs/openshift?topic=openshift-vpc-flavors)
