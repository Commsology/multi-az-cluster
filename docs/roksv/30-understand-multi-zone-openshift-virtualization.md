# Understand multi-zone OpenShift Virtualization on ROKS-V

A multi-zone ROKS-V cluster runs bare metal workers in three zones and keeps one copy of each VM disk per zone, so it survives the loss of a whole zone.

This page describes the design that chapters 31 to 40 build. It has no steps. For a single-zone cluster, start at [chapter 10](10-prepare-the-roks-v-environment.md) instead.

![The multi-zone design. Three zones in the region us-south each hold one bare metal worker and one copy of every ODF block. Arrows between the OSDs show replication. Key Protect, a Transit Gateway and IBM Cloud Logs and Monitoring serve the whole cluster.](images/30-understand-multi-zone-openshift-virtualization.drawio.svg)

[Download the editable diagram](images/30-understand-multi-zone-openshift-virtualization.drawio.svg) to open it in draw.io. The diagram shows the finished design; nothing in it is built on this page.

1. Each zone has one worker with local NVMe drives and OSDs.
2. ODF replicates every block to the other two zones.
3. Key Protect, the Transit Gateway and logging and monitoring are shared by the cluster.

## Terms used in this page

- **ROKS-V:** the self-managed path to OpenShift Virtualization on IBM Cloud. You install and operate ODF, OpenShift Virtualization and the Migration Toolkit for Virtualization (MTV) yourself on a Red Hat OpenShift on IBM Cloud (ROKS) cluster.
- **Zone:** an availability zone, a separate data centre in an IBM Cloud region. This guide uses `us-south-1`, `us-south-2` and `us-south-3` in the region `us-south`.
- **Failure domain:** the unit in which ODF keeps one copy of the data. A rack failure domain keeps copies in different racks. A zone failure domain keeps them in different zones.
- **OSD:** an object storage daemon, the Ceph process that manages one NVMe drive.
- **OVN-Kubernetes:** the network plug-in (CNI) that gives VMs their networking, live migration and network policies.
- **Live migration:** moving a running VM to another node without stopping it.
- **Transit Gateway:** an IBM Cloud service that connects VPCs to each other and to on-premises networks.
- **Key Protect:** the IBM Cloud service that holds the root key for cluster and ODF encryption.

## How multi-zone differs from single-zone

Table 1 compares the two designs.

| Aspect | Single-zone | Multi-zone |
|---|---|---|
| Availability zones | 1 | 3 |
| Minimum worker nodes | 2 (same zone) | 3 (1 per zone) |
| ODF failure domain | Rack-based | Zone-based |
| VM live migration | Within the zone only | Within the zone only |
| Data replication | 3 copies across racks | 3 copies across zones |
| Survives | Rack failure | Full zone failure |
| Cluster creation | `ibmcloud oc cluster create` CLI | REST API (the CLI creates a cluster in 1 zone only) |

## What the cluster contains

Table 2 lists the parts of the complete stack.

| Layer | Part | What it does |
|---|---|---|
| Cluster infrastructure | VPC with subnets in 3 zones | Holds the cluster network. |
| Cluster infrastructure | Bare metal workers, 1 or more per zone, flavor `bx2d.metal.96x384` | Run the VMs and ODF. |
| Cluster infrastructure | OVN-Kubernetes CNI | Provides VM networking, live migration and network policies. |
| Cluster infrastructure | Public and private service endpoints | Give access to the cluster API. |
| Cluster infrastructure | Transit Gateway connection | Connects the VPC to other VPCs and to on-premises networks. |
| Storage | ODF on local NVMe, zone-based failure domains | Stores VM disks. |
| Storage | NFS storage class | Serves legacy applications that need NFS mounts. |
| Security and encryption | Key Protect | Encrypts etcd, secrets, worker node disks and ODF storage. |
| Security and encryption | Secrets Manager | Stores and rotates secrets. |
| Security and encryption | Ceph msgr2 secure mode | Encrypts data in transit. |
| Observability | IBM Cloud Logs | Collects logs centrally. |
| Observability | IBM Cloud Monitoring | Collects metrics and raises alerts. |
| Operators | OpenShift Virtualization operator | Runs VMs. |
| Operators | Migration Toolkit for Virtualization (MTV) | Migrates VMs from other platforms. |

Three facts about the design:

- OVN-Kubernetes is chosen when the cluster is created. It cannot be changed afterward.
- Outbound traffic protection is disabled, so that the cluster can pull images and updates.
- `ibmcloud oc cluster create` takes one `--zone` flag. A cluster with workers in all three zones in one operation is created with the REST API in [chapter 34](34-create-a-multi-zone-cluster-with-the-rest-api.md).

## Bare metal node specification

The guide uses the `bx2d.metal.96x384` flavor. Table 3 gives its specification.

| Specification | Value |
|---|---|
| vCPUs | 96 (48 physical cores) |
| Memory | 384 GB |
| Bandwidth | 100 Gbps |
| Boot disk | 1 x 960 GB SATA M.2 (mirrored) |
| NVMe storage | 8 x 3.2 TB U.2 NVMe SSDs |
| Total local NVMe | 25.6 TB per node |

The `d` in `bx2d` means that the flavor includes local NVMe disks. The flavor name is `bx2d.metal.96x384`.

## How ODF stores data across zones

With a zone failure domain, ODF writes three copies of every block, one in each zone. A zone failure leaves two copies.

| Parameter | Value | Meaning |
|---|---|---|
| `osdSize` | `2980Gi` | The usable size of a 3.2 TB NVMe drive, after the decimal-to-binary conversion. |
| `numOfOsd` | `1` to `8` | The OSDs per node. Start with 1 and scale as needed. |

Usable capacity with three-way replication is `(osdSize x numOfOsd x total_nodes) / 3`. Table 4 gives three examples.

| Nodes | `numOfOsd` | Calculation | Usable capacity |
|---|---|---|---|
| 3 (1 per zone) | 1 | (2980 GiB x 1 x 3) / 3 | about 2.9 TiB |
| 3 (1 per zone) | 8 | (2980 GiB x 8 x 3) / 3 | about 23.3 TiB |
| 6 (2 per zone) | 8 | (2980 GiB x 8 x 6) / 3 | about 46.6 TiB |

With zone failure domains, the zone with the fewest nodes limits the capacity, so every zone has the same number of workers. A 3.2 TB drive provisions as a PV of about 2980 GiB. Check the size with `oc get pv | grep localblock`.

[Choose an ODF storage class for VMs](../common/choose-an-odf-storage-class-for-vms.md) explains the storage classes, including `ocs-storagecluster-ceph-rbd-virtualization`, the class for VM disks.

## What a zone failure does to VMs

Live migration works only between nodes in the same zone. A Ceph RBD volume is zone-local from the point of view of the host. When a zone fails, its VMs are restarted, not migrated, on nodes in the surviving zones, through the copies that ODF holds in those zones. A zone failure therefore causes a VM restart, not a migration with no downtime.

## Next steps

[Prepare the tools and variables for a multi-zone cluster](31-prepare-the-tools-and-variables-for-a-multi-zone-cluster.md) starts the build.

## Where these come from

- [IBM Cloud: deploying ODF on VPC clusters](https://cloud.ibm.com/docs/openshift?topic=openshift-deploy-odf-vpc)
- [IBM Cloud bare metal server profiles](https://cloud.ibm.com/docs/vpc?topic=vpc-bare-metal-servers-profile)
- [Red Hat OpenShift Data Foundation documentation](https://docs.redhat.com/en/documentation/red_hat_openshift_data_foundation)
