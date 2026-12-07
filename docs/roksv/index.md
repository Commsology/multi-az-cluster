# Deploy OpenShift Virtualization on ROKS-V on IBM Cloud VPC

ROKS-V is the self-managed path: you build a ROKS cluster on bare metal workers and install ODF, OpenShift Virtualization, MTV and NMState yourself.

Read the chapters in this order.

The managed alternative is [ROVS](../rovs/index.md). Pages that apply to both are in `docs/common/` and are linked where they fit.

![The chapter groups. Chapters 01 to 03 lead to Terraform (04 to 09) or the CLI (10 to 17) for a single zone, then to verify, fix and remove (18 to 20). The three-zone path, chapters 30 to 40, also starts after chapters 01 to 03.](images/index.drawio.svg)

[Download the editable diagram](images/index.drawio.svg) to open it in draw.io. The bold label is the three-zone path; the other groups are the single-zone path.

1. Chapters 01 to 03 prepare both paths.
2. Chapters 30 to 40 build the three-zone cluster.

## Understand and prepare

Architecture, storage features, tools and sign-in.

- [Understand the ROKS-V architecture on IBM Cloud VPC](01-understand-the-roks-v-architecture.md)
- [Understand ODF advanced features for ROKS-V clusters](02-understand-odf-advanced-features-for-roks-v.md)
- [Prepare tools and sign in to IBM Cloud for ROKS-V](03-prepare-tools-and-sign-in-for-roks-v.md)

## Deploy with Terraform, single zone

Set variables, then create the network, cluster, ODF and operators with one module. These chapters write a single-zone configuration in `eu-de-2`. For a three-zone cluster, use chapters 30 to 40, which create the cluster with the REST API.

- [Set the Terraform variables for a ROKS-V deployment](04-set-terraform-variables-for-roks-v.md)
- [Create the ROKS-V network and services with Terraform](05-create-the-roks-v-network-and-services-with-terraform.md)
- [Create the ROKS-V cluster and ODF with Terraform](06-create-the-roks-v-cluster-and-odf-with-terraform.md)
- [Install the Virtualization and MTV operators with Terraform](07-install-the-operators-with-terraform.md)
- [Create the Terraform outputs for a ROKS-V deployment](08-create-the-roks-v-terraform-outputs.md)
- [Run the ROKS-V Terraform deployment and get kubeconfig](09-run-the-roks-v-terraform-deployment.md)

## Deploy with the CLI, single zone

The same stack built step by step with `ibmcloud`, `oc` and `virtctl`.

- [Prepare the environment file for a ROKS-V cluster](10-prepare-the-roks-v-environment.md)
- [Create the VPC and supporting services for ROKS-V](11-create-the-roks-v-vpc.md)
- [Create a ROKS-V cluster on bare metal workers](12-create-a-roks-v-cluster.md)
- [Enable ODF on local NVMe storage in a ROKS-V cluster](13-enable-odf-on-local-nvme.md)
- [Verify ODF features and add file and object storage](14-verify-odf-and-add-object-and-file-storage.md)
- [Install NMState and OpenShift Virtualization on ROKS-V](15-install-nmstate-and-openshift-virtualization.md)
- [Configure dual-NIC networking for VMs on ROKS-V](16-configure-dual-nic-networking-for-vms.md)
- [Install the Migration Toolkit for Virtualization on ROKS-V](17-install-the-migration-toolkit-for-virtualization.md)

## Verify, fix and remove

Checks, scaling, troubleshooting and teardown.

- [Verify a ROKS-V deployment and scale ODF storage](18-verify-and-scale-a-roks-v-cluster.md)
- [Why is the ODF storage on my ROKS-V cluster not ready?](19-troubleshoot-odf-and-the-operators.md)
- [Delete a ROKS-V deployment and its IBM Cloud resources](20-clean-up-a-roks-v-deployment.md)

## Deploy a multi-zone cluster

Three zones, zone failure domains for ODF, and live migration within a zone. Steps that match the single-zone chapters link to them.

- [Understand multi-zone OpenShift Virtualization on ROKS-V](30-understand-multi-zone-openshift-virtualization.md)
- [Prepare tools and variables for a multi-zone ROKS-V cluster](31-prepare-the-tools-and-variables-for-a-multi-zone-cluster.md)
- [Create a three-zone VPC for a multi-zone ROKS-V cluster](32-create-the-multi-zone-vpc.md)
- [Create IBM Cloud services for a multi-zone ROKS-V cluster](33-create-the-supporting-services.md)
- [Create a three-zone ROKS-V cluster with the REST API](34-create-a-multi-zone-cluster-with-the-rest-api.md)
- [Enable ODF with zone failure domains on a ROKS-V cluster](35-enable-odf-with-zone-failure-domains.md)
- [Install OpenShift Virtualization and MTV on a ROKS-V cluster](36-install-openshift-virtualization-and-mtv-on-a-multi-zone-cluster.md)
- [Connect ROKS-V to Transit Gateway and set the default class](37-connect-to-transit-gateway-and-set-the-default-storage-class.md)
- [Verify a multi-zone ROKS-V deployment with ten checks](38-verify-a-multi-zone-roks-v-deployment.md)
- [Why does ODF fail in my multi-zone ROKS-V cluster?](39-troubleshoot-a-multi-zone-roks-v-cluster.md)
- [Clean up a multi-zone ROKS-V deployment on IBM Cloud](40-clean-up-a-multi-zone-roks-v-deployment.md)

## Shared pages (ROKS-V and ROVS)

- [Choose an ODF storage class for OpenShift Virtualization VMs](../common/choose-an-odf-storage-class-for-vms.md)
- [Create and manage OpenShift Virtualization VMs with virtctl](../common/create-and-manage-a-vm-with-virtctl.md)
- [Add bare metal workers to a ROKS-V or ROVS cluster](../common/add-bare-metal-workers-to-a-cluster.md)
- [Remove a bare metal worker from a ROKS-V or ROVS cluster](../common/remove-a-bare-metal-worker-from-a-cluster.md)
- [Check the zone layout of an OpenShift Virtualization cluster](../common/verify-the-zone-layout.md)
