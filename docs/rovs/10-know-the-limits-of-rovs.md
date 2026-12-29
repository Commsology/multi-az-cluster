# Know the limits of ROVS and when to use ROKS-V instead

ROVS fixes the infrastructure, the add-on, the network and the licence. This page lists every limit and the needs that point to a self-managed ROKS-V cluster.

![What ROVS fixes and what it does not offer. Inside the ROVS cluster: bare metal workers, the always-on add-on, OVN-Kubernetes with fixed MTU, ODF or VPC File, and the OVE licence. Not available on ROVS: VSI workers, Calico and OperatorHub installs of the virtualization operators, which need ROKS-V.](images/10-know-the-limits-of-rovs.drawio.svg)

[Download the editable diagram](images/10-know-the-limits-of-rovs.drawio.svg) to open it in draw.io. Bold labels are limits that ROVS fixes. Grey labels are what ROVS does not offer. The numbers in the diagram match this key:

1. Infrastructure: bare metal workers on VPC in five regions, with RHCOS.
2. Configuration: the add-on, the network plug-in, the MTU and the outbound traffic protection.
3. Storage: ODF or VPC File, chosen at cluster creation.
4. Licence: OVE only.

## Terms used in this page

- **BYOL:** bring your own licence.
- **Cloud Pak entitlement:** a licence entitlement for an IBM Cloud Pak. ROVS does not accept it.
- **OVE:** OpenShift Virtualization Engine, the licence of a ROVS cluster.
- **GPU passthrough and vGPU:** giving a VM a physical GPU, or a share of one.
- **Nested virtualization:** running a hypervisor inside a VM.
- **MTV:** Migration Toolkit for Virtualization.

## Infrastructure limits

- Only VPC bare metal worker nodes. Classic infrastructure and VSI workers are not supported.
- Five regions only: `us-south`, `us-east`, `ca-tor`, `ca-mon` and `eu-de`.
- OCP 4.21 or later.
- RHCOS only. RHEL worker nodes are not supported.
- OVN-Kubernetes only. Calico is not available.

## Configuration limits

- The `openshift-virtualization` add-on is always on. You cannot disable or configure it.
- Installing OpenShift Virtualization, NMState or Node Maintenance from OperatorHub is blocked.
- The Migration Toolkit for Virtualization (MTV, also called Forklift) is not installed. You can install it from OperatorHub and manage it yourself. This was done on a ROVS cluster in November 2026.
- The MTU settings (OVN 8900, nodes 9000) are pre-configured. Do not change them.
- Outbound traffic protection is disabled and cannot be enabled.
- The `entitlement` parameter cannot be set for ROVS clusters or worker pools. ROVS uses OVE only, with no BYOL and no Cloud Pak entitlements.

## Storage limits

- ODF uses local NVMe storage. A node failure can make data temporarily unavailable until Ceph rebalances.
- VPC Block Storage is not deployed and is not available in ROVS clusters.
- VM snapshots are supported, limited by the available storage capacity.
- At least one storage option, ODF or VPC File, must be selected at cluster creation. You cannot add a storage option afterwards.

## Networking limits

- VM live migration works within the same zone only. Moving a VM across zones needs a shutdown and a restart. [Understand multi-zone failure and live migration](08-understand-multi-zone-failure-and-live-migration.md) explains it.
- Kubernetes network policies are supported with some limitations on ROVS.

## Virtual machine limits

- You supply and manage Windows VM licences.
- GPU passthrough and vGPU have limited support.
- Nested virtualization is not supported.
- Migration between different bare metal flavors can have limitations.

## Licensing limits

- OVE licensing only, billed per bare metal instance-hour.
- BYOL and Cloud Pak entitlements are not supported.
- The OVE licence does not cover container-based user workloads beyond the infrastructure components. Use standard ROKS to host container applications.

## When to use ROKS-V instead

Use a self-managed ROKS-V cluster when you need any of these:

- VSI worker nodes
- custom or additional storage backends beyond ODF and VPC File
- full OCP licensing: CI/CD pipelines, Service Mesh, Serverless, Tracing, RHEL guest subscriptions
- RHEL worker nodes
- Calico CNI
- unrestricted OperatorHub access
- cluster creation by CLI, Terraform or API
- fine-grained add-on configuration

[The ROKS-V guide](../roksv/index.md) covers that path.

## Next steps

For the commands and namespaces in one place, see [Look up ROVS namespaces and commands](11-look-up-rovs-namespaces-and-commands.md).

## Where these come from

- [ROVS limitations](https://cloud.ibm.com/docs/openshift?topic=openshift-rovs-limitations)
- [OpenShift Virtualization Service overview](https://cloud.ibm.com/docs/openshift?topic=openshift-rovs-overview)
