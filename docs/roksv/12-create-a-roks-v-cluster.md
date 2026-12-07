# Create a ROKS-V cluster on bare metal workers

Create an encrypted single-zone OpenShift cluster on bare metal workers, check that each worker has two network cards, and disable the block CSI add-on.

By the end of this tutorial you will have:

- a cluster named `ocp-virt-cluster` on OpenShift 4.20 with OVN-Kubernetes, with `ocp-virt-subnet` as its subnet and the workers in zone `eu-de-2`;
- `oc` access to the cluster as an administrator;
- confirmation that every worker reports the network cards `eth0` and `eth1`;
- the VPC Block CSI Driver add-on disabled, and the choice of enabling the VPC File CSI Driver add-on.

![The cluster ocp-virt-cluster runs two bare metal workers in zone eu-de-2 on the subnet ocp-virt-subnet. Each worker has the network cards eth0 and eth1. The cluster uses the Object Storage, Key Protect and Secrets Manager instances from the previous chapter.](images/12-create-a-roks-v-cluster.drawio.svg)

[Download the editable diagram](images/12-create-a-roks-v-cluster.drawio.svg) to open and edit it in draw.io. Grey labels were built in the previous chapter. Bold labels are created here.

1. The cluster, created with the encryption and registry settings of the earlier services (steps 1 to 4).
2. Two bare metal workers, each with `eth0` for cluster traffic and `eth1` for the VM network (step 5).
3. The CSI add-on settings (steps 6 to 8).

## Before you begin

- [Create the VPC and supporting services for ROKS-V](11-create-the-roks-v-vpc.md) is done, and `ocp-virt.env` holds all the IDs it creates.
- `source ocp-virt.env` has run in this shell.
- Your account has quota for bare metal servers of the flavor in `BM_FLAVOR`.
- The `oc` CLI is installed.

## Terms used in this tutorial

- **Worker:** a node that runs your workloads. Here every worker is a bare metal server.
- **OVN-Kubernetes:** the pod network plug-in that OpenShift Virtualization needs. You choose it when you create the cluster. It cannot be changed afterward.
- **RHCOS:** Red Hat Enterprise Linux CoreOS, the operating system of OpenShift workers.
- **CSI driver:** a Container Storage Interface driver, the component that creates and attaches volumes for a storage service.
- **Add-on:** a component that IBM Cloud installs and updates in the cluster for you.
- **Dual-PCI worker:** a bare metal worker with two network cards. `eth0` carries cluster traffic. `eth1` is the carrier for VM networks.
- **Outbound traffic protection:** a cluster setting that limits what the cluster may connect to outside the VPC.

## Step 1: Check the available versions and flavors

Confirm that the OpenShift version in `OCP_VERSION` is offered and that your zone has bare metal flavors. Use 4.20 or later for dual-NIC support. OpenShift Virtualization needs 4.17 at minimum.

```bash
ibmcloud oc versions
ibmcloud oc flavors --zone $ZONE --provider vpc-gen2 | grep metal
```

The first command lists the versions. The second lists the bare metal flavors in the zone. Check that `4.20_openshift` and the flavor in `BM_FLAVOR` appear.

## Step 2: Create the cluster

Create the cluster with bare metal workers in a single zone. The command ties the cluster to the VPC, subnet, Object Storage instance, Key Protect root key and Secrets Manager group that chapter 11 created.

```bash
ibmcloud oc cluster create vpc-gen2 \
  --name $CLUSTER_NAME \
  --version $OCP_VERSION \
  --flavor $BM_FLAVOR \
  --workers $WORKERS_PER_ZONE \
  --vpc-id $VPC_ID \
  --zone $ZONE \
  --subnet-id $SUBNET_ID \
  --cos-instance $COS_CRN \
  --cni $CNI \
  --operating-system RHCOS \
  --kms-instance $KP_INSTANCE_ID \
  --crk $KP_ROOT_KEY_ID \
  --sm-instance $SM_CRN \
  --sm-group $SM_SECRET_GROUP_ID \
  --disable-outbound-traffic-protection
```

These flags set the cluster up.

| Flag | Value | What it does |
|---|---|---|
| `--version`, `--flavor`, `--workers` | `$OCP_VERSION`, `$BM_FLAVOR`, `$WORKERS_PER_ZONE` | Sets the OpenShift version, the worker flavor and the number of workers per zone. |
| `--vpc-id`, `--zone`, `--subnet-id` | `$VPC_ID`, `$ZONE`, `$SUBNET_ID` | Places the workers in the subnet of the VPC. |
| `--cos-instance` | `$COS_CRN` | Names the Object Storage instance for the OpenShift registry. |
| `--cni` | `$CNI` | Selects OVN-Kubernetes. Dual-PCI workers need no extra flag. |
| `--operating-system` | `RHCOS` | Selects the worker operating system. |
| `--kms-instance`, `--crk` | `$KP_INSTANCE_ID`, `$KP_ROOT_KEY_ID` | Encrypts the cluster with the Key Protect root key. |
| `--sm-instance`, `--sm-group` | `$SM_CRN`, `$SM_SECRET_GROUP_ID` | Stores the cluster's secrets in the Secrets Manager group. |
| `--disable-outbound-traffic-protection` | none | Leaves outbound access from the cluster enabled. |

The command returns when IBM Cloud accepts the request. The cluster is not ready yet.

## Step 3: Wait for the cluster and the workers

Bare metal clusters take 2 to 3 hours to create. The first command refreshes the cluster state every 30 seconds. The second lists the workers as they come up.

```bash
watch -n 30 "ibmcloud oc cluster get --cluster $CLUSTER_NAME"

ibmcloud oc workers --cluster $CLUSTER_NAME
```

Stop the `watch` with Ctrl+C when the cluster is ready, then list the workers.

## Step 4: Configure `oc` and check the connection

Download the cluster's configuration and sign in as administrator with `--admin`. Then list the nodes and the cluster version.

```bash
ibmcloud oc cluster config --cluster $CLUSTER_NAME --admin

oc get nodes
oc get clusterversion
```

`oc get nodes` lists one node per worker. `oc get clusterversion` shows the OpenShift version.

## Step 5: Check that every worker has two network cards

Dual-PCI workers get `eth1` automatically on OpenShift 4.20 and later. This loop opens a debug shell on each node and lists its `eth0` and `eth1` cards.

```bash
for n in $(oc get nodes -o name); do
  echo "=== $n ==="
  oc debug $n -- chroot /host ip -br link | grep -E '^(eth0|eth1)'
done
```

Each node prints one line for `eth0` and one for `eth1`.

## Step 6: List the cluster add-ons

A VPC cluster comes with the VPC Block CSI Driver add-on. List the add-ons to see what is installed.

```bash
ibmcloud oc cluster addon ls --cluster $CLUSTER_NAME
```

The output lists each add-on with its version. Look for `vpc-block-csi-driver`.

## Step 7: Disable the VPC Block CSI Driver

The next chapters use ODF with local NVMe storage on the bare metal nodes, so the block driver is not needed. It creates `ibmc-vpc-block-*` storage classes. Disabling it avoids confusion over which storage classes to use. `-f` skips the confirmation.

```bash
ibmcloud oc cluster addon ls --cluster $CLUSTER_NAME | grep vpc-block
ibmcloud oc cluster addon disable vpc-block-csi-driver -c $CLUSTER_NAME -f
ibmcloud oc cluster addon ls --cluster $CLUSTER_NAME
```

The first command shows whether the driver is enabled. The last command no longer lists it as enabled.

## Step 8: Enable the VPC File CSI Driver (optional)

Enable this driver only if you want IBM Cloud managed NFS storage in addition to ODF. It creates `ibmc-vpc-file-*` storage classes. It needs a security group rule that allows TCP port 2049 (NFS) on the worker nodes. ODF provides its own `ocs-storagecluster-*` storage classes, which suit virtualization workloads.

```bash
ibmcloud oc cluster addon versions --addon vpc-file-csi-driver
ibmcloud oc cluster addon enable vpc-file-csi-driver -c $CLUSTER_NAME --version 2.0
```

The first command lists the add-on versions. The second enables version 2.0. Skip it to keep ODF as the only storage.

## Next steps

Go on to [Enable ODF on local NVMe storage](13-enable-odf-on-local-nvme.md). To delete the cluster later, use [Delete a ROKS-V deployment and its IBM Cloud resources](20-clean-up-a-roks-v-deployment.md).

## Where these come from

- [IBM Cloud Kubernetes Service CLI reference](https://cloud.ibm.com/docs/containers?topic=containers-kubernetes-service-cli)
- [IBM Cloud bare metal server profiles](https://cloud.ibm.com/docs/vpc?topic=vpc-bare-metal-servers-profile)
- [VNI management for OpenShift Virtualization](https://cloud.ibm.com/docs/openshift?topic=openshift-vni-virtualization)
- [IBM Cloud cluster encryption](https://cloud.ibm.com/docs/openshift?topic=openshift-encryption)
