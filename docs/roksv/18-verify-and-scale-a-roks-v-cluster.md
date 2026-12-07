# Verify a ROKS-V deployment and scale ODF storage

Run the checks that prove each part of a ROKS-V cluster works, from nodes and ODF to NMState, the VLAN network and MTV, then raise the OSDs per node.

By the end of this tutorial you will have:

- a pass or fail answer for the cluster, ODF, encryption, NFS and object storage, OpenShift Virtualization, NMState, the VLAN network and MTV;
- a list of the VMs and VM instances in the cluster;
- more ODF capacity, from a higher `numOfOsd` value.

This chapter checks and scales what earlier chapters built. It creates no new resources, except the extra OSDs of step 9.

![The checks run against the cluster ocp-virt-cluster: nodes, ODF, encryption, NFS and object storage, OpenShift Virtualization, NMState and the VLAN network, MTV and the VMs. The last step raises the OSDs per node.](images/18-verify-and-scale-a-roks-v-cluster.drawio.svg)

[Download the editable diagram](images/18-verify-and-scale-a-roks-v-cluster.drawio.svg) to open and edit it in draw.io. Bold labels are checked or changed in this tutorial.

1. The cluster and the nodes (step 1).
2. ODF and its storage classes (step 2).
3. Encryption at rest and in transit (step 3).
4. NFS and object storage (step 4).
5. OpenShift Virtualization (step 5).
6. NMState and the dual-NIC network (step 6).
7. MTV (step 7).
8. The VMs (step 8).
9. More OSDs per node (step 9).

## Before you begin

- Chapters [11](11-create-the-roks-v-vpc.md) to [17](17-install-the-migration-toolkit-for-virtualization.md) are done.
- `source ocp-virt.env` has run in this shell, and you are logged in to the cluster with `oc`.

## Terms used in this tutorial

- **OSD:** an object storage daemon. Each OSD manages one NVMe drive. Each bare metal node has 8 NVMe drives.
- **`numOfOsd`:** the ODF add-on parameter for the number of OSDs per node. It runs from 1 to 8.
- **VMI:** a VirtualMachineInstance, a running VM.
- **Usable capacity:** with the default 3-way replication, `(osdSize x numOfOsd x nodes) / 3`.

## Step 1: Check the cluster and the nodes

```bash
oc get nodes -o wide
oc get clusterversion
```

Every node is `Ready`, and the cluster version is the one you created.

## Step 2: Check ODF and its storage classes

```bash
oc get storagecluster -n openshift-storage
oc get storageclass | grep -E 'ocs|noobaa'
```

The StorageCluster is ready, and the output lists the `ocs-storagecluster-*` classes and the NooBaa class.

## Step 3: Check encryption at rest and in transit

The first three commands check the KMS secret and the encryption settings of the StorageCluster. The last two show the network settings and the Ceph message settings. The `ms_` settings show secure mode when msgr2 encryption is on.

```bash
oc get secret ibm-kp-secret -n openshift-storage
oc get storagecluster ocs-storagecluster -n openshift-storage -o yaml | grep -A10 encryption

oc get storagecluster ocs-storagecluster -n openshift-storage -o yaml | grep -A5 network
TOOLS_POD=$(oc get pods -n openshift-storage -l app=rook-ceph-tools -o name | head -1)
oc -n openshift-storage exec -it $TOOLS_POD -- ceph config dump | grep ms_
```

The secret exists, and both settings show encryption on.

## Step 4: Check NFS and object storage

```bash
oc get cephnfs -n openshift-storage
oc get storageclass ocs-storagecluster-ceph-nfs
oc get pods -n openshift-storage | grep nfs

oc get noobaa -n openshift-storage
oc get bucketclass -n openshift-storage
oc get storageclass openshift-storage.noobaa.io
```

The NFS resources, the NFS pods, the NooBaa resource, the bucket class and both storage classes are listed.

## Step 5: Check OpenShift Virtualization

```bash
oc get csv -n openshift-cnv
oc get hyperconverged -n openshift-cnv
```

The CSV phase is `Succeeded`, and `kubevirt-hyperconverged` is listed.

## Step 6: Check NMState and the dual-NIC network

The last command asks ROKS for the network cards of each worker.

```bash
oc get csv -n openshift-nmstate
oc rollout status -n openshift-nmstate daemonset/nmstate-handler
oc get nncp
oc get nnce
oc get clusteruserdefinednetwork
ibmcloud oc workers --cluster $CLUSTER_NAME --output json | jq '.[].networkInterfaces'
```

The policies `br-eth1` and `vpc-vlans` are both `Available`. `oc get nnce` lists the status on each node. `vlan250` is ready. Each worker has a primary and a secondary network card.

## Step 7: Check MTV

```bash
oc get csv -n openshift-mtv
oc get forkliftcontroller -n openshift-mtv
```

The CSV phase is `Succeeded`, and `forklift-controller` is listed.

## Step 8: Check the VMs

```bash
oc get vms -A
oc get vmis -A
```

The commands list every VM and VM instance in all namespaces. To create a test VM first, see [Create and manage OpenShift Virtualization VMs with virtctl](../common/create-and-manage-a-vm-with-virtctl.md).

## Step 9: Add OSDs to scale ODF storage

Each node has 8 NVMe drives and the cluster starts with one OSD per node. To add capacity, raise `numOfOsd`. The commands set the new value in `ocp-virt.env`, load the file, update the add-on and read the StorageCluster status. `NEW_OSD_COUNT="2"` is the example value. The `sed` command differs on macOS (`-i ''`) and Linux (`-i`).

```bash
NEW_OSD_COUNT="2"
if [[ "$OSTYPE" == "darwin"* ]]; then
  sed -i '' "s/^export NUM_OF_OSD=.*/export NUM_OF_OSD=\"$NEW_OSD_COUNT\"/" ocp-virt.env
else
  sed -i "s/^export NUM_OF_OSD=.*/export NUM_OF_OSD=\"$NEW_OSD_COUNT\"/" ocp-virt.env
fi
source ocp-virt.env

ibmcloud oc cluster addon update openshift-data-foundation \
  -c $CLUSTER_NAME \
  --param "numOfOsd=$NUM_OF_OSD"

oc get storagecluster -n openshift-storage -o yaml | grep -A5 status
```

The status block shows the new capacity. To add nodes instead, see [Add bare metal workers to a ROKS-V or ROVS cluster](../common/add-bare-metal-workers-to-a-cluster.md).

## Next steps

If a check fails, use [Why is the ODF storage on my ROKS-V cluster not ready?](19-troubleshoot-odf-and-the-operators.md). To remove the deployment, use [Delete a ROKS-V deployment and its IBM Cloud resources](20-clean-up-a-roks-v-deployment.md).

## Where these come from

- [IBM Cloud: deploying ODF on VPC clusters](https://cloud.ibm.com/docs/openshift?topic=openshift-deploy-odf-vpc)
- [Red Hat OpenShift Data Foundation documentation](https://docs.redhat.com/en/documentation/red_hat_openshift_data_foundation)
- [Red Hat OpenShift Virtualization documentation](https://docs.redhat.com/en/documentation/openshift_container_platform/4.20/html/virtualization/index)
- [Red Hat Migration Toolkit for Virtualization documentation](https://docs.redhat.com/en/documentation/migration_toolkit_for_virtualization)
