# Create a ROVS cluster in the IBM Cloud console

Create an OpenShift Virtualization Service cluster in the IBM Cloud console, with workers in three zones and ODF storage for VM disks.

ROVS cluster creation is console-only. No CLI, API or Terraform path creates a Virtualization Service cluster, and `ibmcloud ks cluster create` creates standard ROKS clusters, not ROVS. Use the console for creation. Use the CLI afterwards for verification and day-2 operations. By the end of this tutorial you will have:

- a ROVS cluster with OCP 4.21 or later, workers in at least three zones and one subnet per zone;
- the OpenShift Virtualization operator, NMState, Node Maintenance and ODF with local NVMe storage installed and managed by IBM;
- a cluster in the `Normal` state with master status `Ready`.

![A ROVS cluster in a VPC. Workers in three zones, one subnet per zone. The openshift-virtualization add-on installs the OpenShift Virtualization, NMState and Node Maintenance operators and ODF on the workers.](images/04-create-a-rovs-cluster-in-the-console.drawio.svg)

[Download the editable diagram](images/04-create-a-rovs-cluster-in-the-console.drawio.svg) to open it in draw.io. Grey labels are the VPC and subnets that exist before this tutorial. Bold labels are created here. Callout 1 is the ROVS cluster (steps 1 to 9). Callout 2 is the bare metal workers (step 5). Callout 3 is the openshift-virtualization add-on that installs the operators and ODF (steps 3 and 9).

## Before you begin

- You have the roles in [Check regions, flavors and prerequisites](02-check-regions-flavors-and-prerequisites.md), and you know the region, zones and `openshift-vs` flavor you will use.
- A VPC with one subnet in each of three zones exists, or you create one in step 4. [Plan the zones, subnets and workers](03-plan-the-zones-subnets-and-workers.md) gives the layout.
- A Cloud Object Storage instance exists, or you create one in step 6. The internal registry uses it.

## Terms used in this tutorial

- **Add-on:** a managed component that the cluster installs and updates. `openshift-virtualization` is the add-on that installs the virtualization operators.
- **ACM (Advanced Cluster Management):** the Red Hat tool that manages many clusters. A hub cluster runs it.
- **ODF local storage mode:** ODF built on the local NVMe disks of the workers.
- **File Storage for VPC:** IBM Cloud file shares that a cluster can use for volumes. On ROVS it is a beta alternative to ODF.
- **KMS root key:** a key in a key management service that encrypts other keys. Here it encrypts worker disks or Kubernetes secrets.
- **Internal registry:** the image registry inside the cluster. It stores its data in a Cloud Object Storage instance.
- **Outbound traffic protection:** a cluster setting that blocks outbound traffic. ROVS leaves it off.

## Step 1: Open the create page

Open the OpenShift Virtualization section of the console. All the steps that follow happen in the console.

1. Sign in to the [IBM Cloud console](https://cloud.ibm.com/).
2. Go to **Infrastructure** > **OpenShift Virtualization**.
3. Click **Create cluster**.

The create page opens with the fixed settings of step 2 already filled in.

## Step 2: Review the fixed settings and choose the OpenShift version

IBM fixes five settings for ROVS clusters. The page shows them, and you cannot change them.

| Setting | Fixed value |
|---------|-------------|
| Orchestrator | Red Hat OpenShift on IBM Cloud |
| Infrastructure | VPC |
| Machine type | Bare metal |
| Operating system | Red Hat CoreOS (RHCOS) |
| Networking plug-in | OVN-Kubernetes |

Select OpenShift 4.21 or later. ROVS requires OCP 4.21 or later, and the console preselects the latest supported version.

## Step 3: Choose the virtualization integrations

Choose the components to install. The cluster applies them after provisioning completes.

| Integration | Required or optional | Notes |
|-------------|----------------------|-------|
| OpenShift Virtualization operator | Required | Pre-configured with defaults; cannot be customized |
| Advanced Cluster Management (ACM) | Optional | Configures the cluster as an ACM hub for multi-cluster management |
| OpenShift Data Foundation (ODF) | Required for VM disk storage | Local storage mode |
| File Storage for VPC | Optional (beta) | Alternative to ODF |

Select at least one storage option, ODF or File Storage for VPC. Without storage, VM disks cannot be provisioned. You cannot add a storage option after the cluster exists.

## Step 4: Select the VPC and the locations

Choose an existing VPC or create one. The VPC must be in one of the five supported regions. Then select the worker zones: choose at least three zones, and for each zone confirm or select the subnet to use. One subnet in each zone is the layout from the planning page.

The console shows the zones and subnets you selected.

## Step 5: Configure the worker pool

Set the flavor, the worker count and encryption of the first worker pool.

| Option | Value |
|--------|-------|
| Flavor | A bare metal flavor with the `openshift-vs` tag. With ODF, the flavor has local NVMe (`d` suffix), for example `bx2d.metal.96x384` |
| Worker nodes per zone | IBM gives 3 as the minimum for high availability ([Creating an OpenShift Virtualization Service cluster](https://cloud.ibm.com/docs/openshift?topic=openshift-rovs-cluster-create)) |
| Worker pool encryption | Optional. Enable a KMS root key to encrypt the worker node disks |

## Step 6: Configure networking

- **Endpoint:** choose **Private & public** (the default) or **Private only**.
- **Internal registry:** select or create a Cloud Object Storage instance.

No networking plug-in choice appears, because OVN-Kubernetes and its MTU settings are fixed.

## Step 7: Configure security (optional)

- **Cluster encryption:** enable KMS integration to encrypt Kubernetes secrets.
- **Ingress secrets management:** connect an IBM Secrets Manager instance.
- **VPC security groups:** apply custom security groups. They replace the default VPC security group.
- **Outbound traffic protection:** the option is off on ROVS clusters and cannot be turned on.

## Step 8: Name the cluster

- **Cluster name:** a unique name, for example `my-rovs-cluster`.
- **Resource group:** the resource group for the cluster.
- **Tags:** optional. Tags help you organise resources across the account.

## Step 9: Review and create

Check that the list of integrations includes the OpenShift Virtualization operator and your storage option or options. Review the estimated cost, which is the bare metal nodes plus the OVE licence per instance-hour. Click **Create**.

Provisioning typically takes 30 to 45 minutes. Follow it in the console under **OpenShift** > **Clusters**. The cluster is ready when its state is `Normal` and its master status is `Ready`.

The cluster installs these components, and none can be disabled:

- the OpenShift Virtualization operator, through the `openshift-virtualization` add-on;
- the NMState operator;
- the Node Maintenance operator;
- ODF with local NVMe storage, which provides the `ocs-storagecluster-ceph-rbd-virtualization` storage class;
- OVN-Kubernetes with fixed MTU settings (OVN 8900, nodes 9000).

## Next steps

Next, [verify the new cluster](05-verify-a-new-rovs-cluster.md).

## Where these come from

- [Creating a ROVS cluster](https://cloud.ibm.com/docs/openshift?topic=openshift-rovs-cluster-create)
- [OpenShift Virtualization Service documentation](https://cloud.ibm.com/docs/openshift?topic=openshift-openshift-virtualization-service)
