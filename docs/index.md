# Choose a path to OpenShift Virtualization on IBM Cloud VPC

Choose between ROKS-V, where you build and manage the cluster, and ROVS, where IBM manages the virtualization add-on, then follow that path's guides in order.

![Two paths to OpenShift Virtualization on IBM Cloud VPC. On the ROKS-V path you create the cluster and install ODF, OpenShift Virtualization, MTV and NMState. On the ROVS path you create the cluster in the console and IBM installs and manages the add-on and ODF. Both paths share guides for VMs, the storage class and the zone layout.](common/images/choose-a-path.drawio.svg)

[Download the editable diagram](common/images/choose-a-path.drawio.svg) to open it in draw.io. Bold labels are the parts of each path that the guides cover. Each number matches a line of the key.

Key to the diagram:

1. ROKS-V is the self-managed path. You create the cluster on bare metal workers and install the operators yourself.
1. ROVS is the managed path. You create the cluster in the IBM Cloud console. IBM installs and manages the virtualization operators and ODF storage through an always-on add-on.
1. Pages for both paths cover the zone layout, the storage class for VMs, the first VM and adding workers.

## Terms used in this page

- **ROKS-V:** Red Hat OpenShift on IBM Cloud with OpenShift Virtualization that you install and manage yourself.
- **ROVS:** the Red Hat OpenShift Virtualization Service on IBM Cloud. IBM manages the virtualization add-on.
- **ODF:** OpenShift Data Foundation, the storage that holds the VM disks.
- **MTV:** Migration Toolkit for Virtualization. On ROVS it is not installed for you, and you can install it from OperatorHub.
- **NMState:** the operator that sets node network configuration.

## Reading order

1. [Deploy OpenShift Virtualization on ROKS-V on IBM Cloud VPC](roksv/index.md) lists the ROKS-V chapters: prepare, deploy with Terraform or the CLI, verify, and the three-zone path.
1. [OpenShift Virtualization Service (ROVS) on IBM Cloud](rovs/index.md) lists the ROVS chapters: plan, build, operate, troubleshoot and reference.
1. [Know the limits of ROVS and when to use ROKS-V instead](rovs/10-know-the-limits-of-rovs.md) lists what ROVS does not offer.

## Guides for both paths

- [Check the zone layout of an OpenShift Virtualization cluster](common/verify-the-zone-layout.md)
- [Choose an ODF storage class for OpenShift Virtualization VMs](common/choose-an-odf-storage-class-for-vms.md)
- [Create and manage OpenShift Virtualization VMs with virtctl](common/create-and-manage-a-vm-with-virtctl.md)
- [Add bare metal workers to a ROKS-V or ROVS cluster](common/add-bare-metal-workers-to-a-cluster.md)
- [Remove a bare metal worker from a ROKS-V or ROVS cluster](common/remove-a-bare-metal-worker-from-a-cluster.md)

## Next steps

To start the self-managed path, open the ROKS-V chapters. To start the managed path, open the ROVS chapters.
