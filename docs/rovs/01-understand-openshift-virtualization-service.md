# Understand OpenShift Virtualization Service on IBM Cloud

OpenShift Virtualization Service (ROVS) is an IBM Cloud cluster type that installs the virtualization operators and ODF storage for you and manages them.

This page explains what ROVS contains, how it differs from a self-managed ROKS-V cluster, and which settings IBM fixes. It has no steps.

![The contents of a ROVS cluster: the openshift-virtualization add-on and its parent operator, the three operators it installs, ODF storage in the openshift-storage namespace, and the bare metal workers.](images/01-understand-openshift-virtualization-service.drawio.svg)

[Download the editable diagram](images/01-understand-openshift-virtualization-service.drawio.svg) to open it in draw.io. Bold labels are what a ROVS cluster contains. The numbers in the diagram match this key:

1. The parent operator of the add-on, in the `ibm-openshift-virt-operator` namespace.
2. The three operators that the add-on installs: OpenShift Virtualization (HCO and KubeVirt), NMState and Node Maintenance.
3. ODF storage on the local NVMe disks, with the VM storage class.
4. The bare metal worker nodes that run the VMs and hold the NVMe disks.

## Terms used in this page

- **ROVS (OpenShift Virtualization Service):** a Red Hat OpenShift on IBM Cloud cluster type for running virtual machines. IBM installs and manages its virtualization components.
- **ROKS-V:** a standard Red Hat OpenShift on IBM Cloud cluster on which you install and operate the virtualization operators yourself. This repository calls that path "self-managed".
- **OVE (OpenShift Virtualization Engine):** the licence of a ROVS cluster. It is billed per bare metal instance-hour.
- **OCP:** OpenShift Container Platform, the Red Hat Kubernetes distribution that the cluster runs.
- **Add-on:** a managed IBM Cloud component that you inspect with `ibmcloud ks cluster addon`. The `openshift-virtualization` add-on installs and updates the virtualization operators.
- **HCO and KubeVirt:** the HyperConverged Cluster Operator (HCO) installs KubeVirt, the part of OpenShift that runs virtual machines.
- **NMState operator:** the operator that sets node network configuration through Kubernetes objects.
- **Node Maintenance operator:** the operator that puts a node into maintenance and moves its workloads away.
- **ODF (OpenShift Data Foundation):** the storage layer built on Ceph. On ROVS it uses the local NVMe disks of the bare metal workers.
- **Custom resource (CR):** an object of a type that an operator adds to Kubernetes.
- **OVN-Kubernetes:** the cluster network plug-in (CNI) that ROVS uses.
- **MTU:** the largest packet size, in bytes, that a network interface sends without splitting it.
- **Outbound traffic protection:** a cluster setting that blocks outbound traffic from the cluster. ROVS forces it off.
- **RHCOS:** Red Hat CoreOS, the operating system of every ROVS worker node.
- **MTV (Migration Toolkit for Virtualization):** the Red Hat tool, also called Forklift, that migrates VMs from VMware and other hypervisors.
- **OperatorHub:** the Red Hat catalogue from which operators are normally installed.
- **Z-stream update:** a patch update within one minor version, for example within 4.21.

## What ROVS is

ROVS is a pre-configured cluster offering. It installs OpenShift Virtualization (HCO and KubeVirt), NMState and the Node Maintenance operator while the cluster is created. ODF storage on local NVMe is ready for VM disks as soon as the cluster reaches the `Normal` state. The cluster uses an OVE licence billed per bare metal instance-hour.

ROVS clusters are VPC-only, bare-metal-only and RHCOS-only. There is no option for VSI workers or Classic infrastructure. Every worker node runs Red Hat CoreOS and uses OVN-Kubernetes with fixed MTU settings.

## How ROVS differs from ROKS-V

| Feature | ROVS | ROKS-V (self-managed) |
|---------|------|-----------------------|
| Minimum OCP version | 4.21+ | 4.17+ |
| Setup time | 30-45 minutes (automated) | Several hours (manual steps) |
| Operator installation | Managed by the `openshift-virtualization` add-on | Manual, through OperatorHub or the CLI |
| Add-on control | Always on; cannot be disabled or configured | Full control |
| Licensing | OVE only, per bare metal instance-hour | Full OCP licence |
| Storage | ODF on local NVMe (pre-configured) or VPC File (beta) | Flexible: ODF, VPC File, custom |
| VM-disk storage class | `ocs-storagecluster-ceph-rbd-virtualization` | `ocs-storagecluster-ceph-rbd-virtualization` |
| Networking CNI | OVN-Kubernetes, fixed | OVN-Kubernetes, required and set at creation |
| MTU | 8900 (OVN) and 9000 (nodes), fixed | Configurable; the same values are used |
| Outbound traffic protection | Forced off | Configurable; must be disabled for image pulls |
| Migration Toolkit (MTV) | Not installed; you can install it from OperatorHub | Manual install, fully supported |
| Worker node types | Bare metal only (RHCOS) | Bare metal only (RHCOS) |
| Cluster creation path | Console only | CLI, Terraform or console |
| OperatorHub installs of the virtualization operators | Blocked | Allowed |

ROVS fits when you want a fast, low-overhead way to run VMs on IBM Cloud and do not need custom storage, full OCP licensing, VSI workers, Calico CNI or custom operator configuration.

ROKS-V fits when you need VSI workers, custom storage backends, full OCP licensing features (CI/CD pipelines, Service Mesh, Serverless), RHEL nodes, Calico CNI or OperatorHub freedom. [The ROKS-V guide](../roksv/index.md) covers that path. [Limitations and when to use ROKS-V](10-know-the-limits-of-rovs.md) lists the full set of reasons.

## What a ROVS cluster contains

```text
IBM Cloud VPC
└── ROVS Cluster (OCP 4.21+, RHCOS, OVN-Kubernetes)
    ├── Bare metal worker nodes (openshift-vs flavors, d suffix = local NVMe)
    │   MTU: OVN 8900 / node 9000 (fixed, cannot change)
    │   Outbound traffic protection: disabled (forced off)
    ├── openshift-virtualization add-on (managed, always-on)
    │   ├── OpenShift Virtualization Operator (HCO/KubeVirt) -> openshift-cnv
    │   ├── NMState Operator                                  -> openshift-nmstate
    │   └── Node Maintenance Operator                         -> openshift-operators
    ├── ibm-openshift-virt-operator namespace
    │   └── ibmopenshiftvirtualizations.openshiftvirt.ibm.io (parent CR)
    └── ODF (pre-configured, local NVMe) -> openshift-storage
        └── ocs-storagecluster-ceph-rbd-virtualization (default VM storage class)
```

The [quick reference](11-look-up-rovs-namespaces-and-commands.md) lists every namespace in one table.

## The openshift-virtualization add-on

The `openshift-virtualization` add-on is the meta-operator that manages the whole virtualization stack.

- **Always on.** It is enabled when the cluster is created. You cannot enable, disable or configure it.
- **No user parameters.** `ibmcloud ks cluster addon options --addon openshift-virtualization` returns no configurable options.
- **OperatorHub is blocked.** Installing OpenShift Virtualization, NMState or Node Maintenance from Red Hat OperatorHub is blocked on ROVS clusters. The add-on makes all installations.
- **Z-stream updates are automatic.** They arrive through the `stable` channel, with at least one week of advance notice.
- **Minor-version upgrades are manual.** Upgrade the cluster first, then update the add-on version. [Update the openshift-virtualization add-on](06-update-the-openshift-virtualization-add-on.md) gives the steps.
- **A mirrored operator catalogue.** The add-on sets one up in `openshift-marketplace`.

The add-on has a parent custom resource. This command shows it:

```bash
oc get ibmopenshiftvirtualizations.openshiftvirt.ibm.io -n ibm-openshift-virt-operator -o yaml
```

## Storage

ODF is configured on local NVMe storage while the cluster is created. ROVS clusters have no VPC Block Storage. VPC File Storage is available as a beta alternative to ODF. You select at least one of ODF or VPC File when you create the cluster.

The VM-disk storage class is `ocs-storagecluster-ceph-rbd-virtualization`, and VM disks use it. [Choose an ODF storage class for VMs](../common/choose-an-odf-storage-class-for-vms.md) explains the class, its `krbd:rxbounce` option and the usable capacity.

## Networking

| Parameter | Value |
|-----------|-------|
| CNI | OVN-Kubernetes (fixed) |
| OVN MTU | 8900 (fixed) |
| Node MTU | 9000 (fixed) |
| Outbound traffic protection | Disabled (forced off, cannot be enabled) |

Do not change the MTU settings on a ROVS cluster. They are pre-configured, and changing them breaks VM networking.

## Next steps

Next, [check the regions, flavors and prerequisites](02-check-regions-flavors-and-prerequisites.md).

## Where these come from

- [OpenShift Virtualization Service overview](https://cloud.ibm.com/docs/openshift?topic=openshift-rovs-overview)
- [ROVS limitations](https://cloud.ibm.com/docs/openshift?topic=openshift-rovs-limitations)
- [Managing the openshift-virtualization add-on](https://cloud.ibm.com/docs/openshift?topic=openshift-rovs-addon-virtualization)
- [OpenShift Virtualization documentation (Red Hat)](https://docs.redhat.com/en/documentation/openshift_container_platform/4.21/html/virtualization)
