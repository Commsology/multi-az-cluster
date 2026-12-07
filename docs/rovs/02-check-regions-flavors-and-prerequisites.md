# Check regions, flavors and prerequisites for a ROVS cluster

Check the region, the bare metal flavor, the IAM roles, the VPC rules and the command-line tools that a ROVS cluster needs, before you create it.

This page is a checklist with the commands that read the flavor details. It creates nothing.

![What to check before creating a ROVS cluster: IAM roles and command-line tools on your workstation, and in one of five regions a VPC with three zones, each with a 256-address subnet and a bare metal flavor that has the openshift-vs tag.](images/02-check-regions-flavors-and-prerequisites.drawio.svg)

[Download the editable diagram](images/02-check-regions-flavors-and-prerequisites.drawio.svg) to open it in draw.io. Bold labels are what this page checks. The numbers in the diagram match this key:

1. The IAM platform roles you need.
2. The command-line tools you install.
3. One subnet with 256 addresses in each zone, outside the reserved ranges.
4. A bare metal flavor with the `openshift-vs` tag, offered in each zone.

## Terms used in this page

- **Flavor:** the size and type of a worker node, for example `bx2d.metal.96x384`. A bare metal flavor name contains `metal`.
- **`openshift-vs` tag:** the tag on a bare metal flavor that marks it as usable in a ROVS cluster.
- **Local NVMe:** fast disks that are physically in the bare metal server. ODF builds its storage on them.
- **Platform role:** an IAM role (Operator, Editor, Administrator) that controls what you can do with a service.
- **Subnet:** a range of IP addresses inside a VPC zone.

## Supported regions

ROVS is available in five IBM Cloud regions. Each region has three zones.

| Region | Location | Zones |
|--------|----------|-------|
| `us-south` | Dallas | us-south-1, us-south-2, us-south-3 |
| `us-east` | Washington DC | us-east-1, us-east-2, us-east-3 |
| `ca-tor` | Toronto | ca-tor-1, ca-tor-2, ca-tor-3 |
| `ca-mon` | Montreal | ca-mon-1, ca-mon-2, ca-mon-3 |
| `eu-de` | Frankfurt | eu-de-1, eu-de-2, eu-de-3 |

## Bare metal flavors

ROVS requires bare metal worker nodes with the `openshift-vs` tag. A flavor with a `d` suffix, such as `bx2d.metal.96x384` or `mx2d.metal.96x768`, includes the local NVMe storage that ODF needs.

| Flavor suffix | Example | Local NVMe | ODF local storage |
|---------------|---------|------------|-------------------|
| `d` | `bx2d.metal.96x384` | Yes | Required for ODF |
| `d` | `mx2d.metal.96x768` | Yes | Required for ODF |
| None | | No | Cannot use local storage mode |

Bare metal capacity is not guaranteed in every zone. The `Available capacity in zones` column of `ibmcloud is bare-metal-server-profiles` lists the zones that have a free server of each profile; [Plan the zones, subnets and workers for a ROVS cluster](03-plan-the-zones-subnets-and-workers.md) shows how to read it. Subnets in at least three zones give the most scheduling options.

List the bare metal flavors in a zone:

```bash
ibmcloud ks flavors --zone <zone> --provider vpc-gen2 | grep metal
```

`<zone>` is a zone name from the regions table, for example `us-south-1`. Check every zone that the cluster will use.

Check that one flavor supports ROVS:

```bash
ibmcloud ks flavor get --flavor <flavor> --zone <zone> --provider vpc-gen2
```

`<flavor>` is a flavor name from the first command. Look for `openshift-vs` in the tags of the output. A flavor without that tag cannot be used in a ROVS cluster.

## IAM permissions

| Service | Required role |
|---------|---------------|
| Red Hat OpenShift on IBM Cloud (containers) | Operator platform role |
| VPC Infrastructure Services | Editor or Administrator platform role |

## VPC and network requirements

- A VPC in one of the five supported regions.
- Subnets in at least three zones for high availability, with 256 IP addresses per subnet.
- None of these reserved ranges in your subnets: `172.16.0.0/16`, `172.18.0.0/16`, `172.19.0.0/16`, `172.20.0.0/16`. IBM Cloud and the OVN-Kubernetes pod and service ranges use them.
- Do not delete a VPC subnet that is attached to your cluster or worker pools. Deleting it can break load balancers that use IP addresses from that subnet and prevent new load balancers from being created.

[Plan the zones, subnets and workers](03-plan-the-zones-subnets-and-workers.md) gives the subnet layout and the worker counts.

## Command-line tools

| Tool | Purpose |
|------|---------|
| `ibmcloud` CLI | Cluster management, add-on inspection, worker pool operations |
| `ibmcloud ks` plug-in | Kubernetes Service and OpenShift operations |
| `oc` (OpenShift CLI) | Kubernetes API, operator verification, VM management |
| `virtctl` | VM lifecycle: start, stop, migrate, console |

Install the IBM Cloud CLI and the Kubernetes Service plug-in. The first command is for macOS.

```bash
curl -fsSL https://clis.cloud.ibm.com/install/osx | sh
ibmcloud plugin install container-service
```

`oc` comes from the OpenShift web console after the cluster exists: choose **Actions > Connect via CLI**. [Create and manage OpenShift Virtualization VMs with virtctl](../common/create-and-manage-a-vm-with-virtctl.md) installs `virtctl`.

## Next steps

Next, [plan the zones, subnets and workers](03-plan-the-zones-subnets-and-workers.md).

## Where these come from

- [Creating a ROVS cluster](https://cloud.ibm.com/docs/openshift?topic=openshift-rovs-cluster-create)
- [VPC subnet planning](https://cloud.ibm.com/docs/openshift?topic=openshift-vpc-subnets)
- [IBM Cloud bare metal worker flavors](https://cloud.ibm.com/docs/openshift?topic=openshift-vpc-flavors)
