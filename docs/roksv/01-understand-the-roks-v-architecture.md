# Understand the ROKS-V architecture on IBM Cloud VPC

ROKS-V runs OpenShift Virtualization on a self-managed ROKS cluster of bare metal workers. This page lists its components, networking and worker flavor.

The guide set covers one complete setup: a VPC cluster with bare metal workers, OpenShift Data Foundation (ODF) on local NVMe storage, the Virtualization operator and the Migration Toolkit for Virtualization (MTV). You install and operate ODF, the Virtualization operator, MTV and NMState yourself. In the managed service, ROVS, IBM installs the Virtualization operator and NMState for you. You choose the storage (ODF or VPC File Storage) when you create the cluster, and you install MTV yourself if you need it.

This is an architecture page. It has no steps. The next page is [Understand ODF advanced features for ROKS-V](02-understand-odf-advanced-features-for-roks-v.md).

![The ROKS cluster in zone eu-de-2 of a VPC in eu-de has bare metal workers, ODF storage, OpenShift Virtualization with MTV, and the NMState Operator. The cluster uses Key Protect, Secrets Manager, Cloud Logs and Cloud Monitoring.](images/01-understand-the-roks-v-architecture.drawio.svg)

[Download the editable diagram](images/01-understand-the-roks-v-architecture.drawio.svg) to open and edit it in draw.io. Bold labels are the components of the stack.

1. The bare metal workers, each with the network cards `eth0` and `eth1`.
2. ODF on the local NVMe drives, with NFS and NooBaa object storage.
3. Key Protect and Secrets Manager.
4. OpenShift Virtualization, MTV and the NMState Operator.
5. Cloud Logs and Cloud Monitoring.

## Terms used on this page

- **ROKS:** Red Hat OpenShift on IBM Cloud, the managed OpenShift control plane on IBM Cloud VPC. ROKS-V adds OpenShift Virtualization to it and leaves the operators to you.
- **ROVS:** the Red Hat OpenShift Virtualization Service, where IBM manages the operators through an add-on.
- **OVN-Kubernetes:** the network plug-in (CNI) of the cluster. VM networking, live migration and network policies need it.
- **Bare metal worker:** a worker that is a physical server. Nested virtualization support makes it able to host VMs.
- **ODF (OpenShift Data Foundation):** replicated storage built on Ceph that uses the local NVMe drives of the workers.
- **NooBaa / MCG:** the Multicloud Object Gateway of ODF. It provides S3-compatible object storage.
- **NMState:** an operator that applies node-network configuration from declarative manifests.
- **NNCP (`NodeNetworkConfigurationPolicy`):** the NMState manifest that sets the network configuration of nodes.
- **OVS bridge:** an Open vSwitch software switch on the node. Here it is `br-eth1`.
- **ClusterUserDefinedNetwork (CUDN):** an OVN-Kubernetes network that you define for the whole cluster. A Localnet type connects VMs to a physical network.
- **VLAN:** a virtual LAN tag. This guide uses VLAN 250.
- **VNI (virtual network interface):** the IBM Cloud VPC network interface object that carries VM traffic.
- **Key Protect:** the IBM Cloud key management service.

## Components of the stack

| Layer | Component | What it does |
|---|---|---|
| Cluster infrastructure | VPC cluster with bare metal workers | Nested virtualization support |
| | OVN-Kubernetes CNI | Required for VM networking, live migration and network policies |
| | Public and private service endpoints | Cluster API access |
| Storage | ODF with local NVMe storage | Required for VM disks and live migration |
| | NFS storage class | Legacy applications that need NFS mounts |
| | Object storage (NooBaa/MCG) | S3-compatible object storage |
| Security and encryption | Key Protect | Encrypts the cluster (etcd, secrets, worker node disks) and ODF storage |
| | Secrets Manager | Stores and rotates secrets |
| | Encryption in transit | Ceph msgr2 secure mode encrypts all data over the network |
| Observability | IBM Cloud Logs | Central logging |
| | IBM Cloud Monitoring | Metrics and alerting |
| Operators | OpenShift Virtualization Operator | Runs VMs |
| | Kubernetes NMState Operator | Declarative node-network configuration, required for the `eth1` OVS bridge that backs VNI VM traffic |
| | Migration Toolkit for Virtualization (MTV) | Migrates VMs from other platforms |

### Constraints that apply to every deployment

- OVN-Kubernetes must be specified when you create the cluster (`--cni OVNKubernetes`). The cluster cannot change it afterwards.
- Outbound traffic protection is disabled (`--disable-outbound-traffic-protection`), so that image pulls and updates work.
- Both the public and the private service endpoint are enabled.
- OCP 4.20 and later bare metal workers expose dual PCI interfaces: `eth0` for cluster traffic and `eth1` for VM bridging. See the next section. These pages create new clusters. Changing an existing single-NIC bare metal cluster is not supported.

## Dual-NIC networking

On OCP 4.20 and later, a bare metal worker on IBM Cloud VPC has two static PCI network interfaces. ROKS provisions both with the worker, so the VPC needs no extra plumbing.

| Interface | Role |
|---|---|
| `eth0` | Primary: cluster traffic, pod network, master communication, overlay user-defined networks (UDNs) |
| `eth1` | Secondary: dedicated to VM bridging through an OVS bridge named `br-eth1` |

Each worker reports both NICs through the ROKS API. The output of `ibmcloud oc workers --cluster ... --output json` shows `networkInterfaces` with one entry where `primary` is `true` and one where it is `false`. Both interfaces sit on the same VPC subnet as the cluster.

VMs reach the second NIC through an OVN Localnet `ClusterUserDefinedNetwork` that is mapped to `br-eth1`. Two `NodeNetworkConfigurationPolicy` manifests, applied through the NMState Operator, configure the bridge and the OVN bridge mappings. [Configure dual-NIC networking for VMs](16-configure-dual-nic-networking-for-vms.md) applies them.

The traffic path of a VM's second NIC:

```text
VM secondary NIC -> Localnet UDN (vlan250) -> br-eth1 (OVS) -> eth1 -> VLAN 250 on VPC
```

The feature has these constraints:

- It needs **OCP 4.20 or later** and OVN-Kubernetes, which OpenShift Virtualization already requires.
- It needs the NMState Operator on the cluster.
- The VLAN range is 1 to 500.
- A Localnet UDN can be a VM's secondary network only, never the primary.
- The IBM Cloud account must be allowlisted for the feature.
- It needs the IAM **Editor** or **Administrator** role on VPC Infrastructure Services, in addition to the **Operator** role on Kubernetes Service.

## Worker flavor

The guide uses the `bx2d.metal.96x384` bare metal flavor. The `ibmcloud is bare-metal-server-profiles` command lists the same profile as `bx2d-metal-96x384`, with 1 x 960 GB and 8 x 3200 GB of storage, and offers it in `eu-de-1` and `eu-de-2`.

| Specification | Value |
|---|---|
| vCPUs | 96 |
| Memory | 384 GB |
| Bandwidth | 100 Gbps |
| Boot disk | 1 x 960 GB |
| NVMe storage | 8 x 3.2 TB local NVMe drives |
| Network | Dual PCI interfaces: `eth0` for cluster traffic, `eth1` for VM bridging |

The `d` in `bx2d` means that the flavor includes local NVMe disks that ODF can use in local storage mode. Confirm the count and size of the drives with `ibmcloud is bare-metal-server-profile <profile-name>`, and with `oc get pv | grep localblock` after the cluster is up. Do this before you fix `osdSize` and `numOfOsd` in `ocp-virt.env` or `terraform.tfvars`. [Choose an ODF storage class for VMs](../common/choose-an-odf-storage-class-for-vms.md) explains how those two values give usable capacity.

The multi-zone chapters use the same flavor.

## Next steps

Continue with [Understand ODF advanced features for ROKS-V](02-understand-odf-advanced-features-for-roks-v.md).

## Where these come from

- [IBM Cloud OpenShift version information](https://cloud.ibm.com/docs/openshift?topic=openshift-openshift_versions)
- [IBM Cloud bare metal profiles](https://cloud.ibm.com/docs/vpc?topic=vpc-bare-metal-servers-profile)
- [VNI management for OpenShift Virtualization](https://cloud.ibm.com/docs/openshift?topic=openshift-vni-virtualization)
- [IBM Cloud VPC: virtual network interfaces](https://cloud.ibm.com/docs/vpc?topic=vpc-vni-about)
