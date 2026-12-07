# Verify a multi-zone ROKS-V deployment with ten checks

Run ten checks that confirm the nodes, ODF, its encryption and failure domains, the operators, the Transit Gateway connection and the VMs of the cluster.

By the end of this tutorial you will have confirmed:

- three bare metal nodes, one per zone, and the cluster version;
- a Ready StorageCluster with a zone failure domain;
- encryption at rest and in transit, and the NFS storage class;
- the OpenShift Virtualization and MTV operators and the Transit Gateway connection;
- the list of VMs and VM instances.

This chapter changes nothing, so it has no diagram.

![The oc client reads the cluster ocp-virt-mz-cluster. The checks cover the nodes, the StorageCluster and its failure domain, encryption, the NFS storage class, OpenShift Virtualization, MTV, the Transit Gateway connection and the VMs.](images/38-verify-a-multi-zone-roks-v-deployment.drawio.svg)

[Download the editable diagram](images/38-verify-a-multi-zone-roks-v-deployment.drawio.svg) to open it in draw.io. Bold labels with a number are the objects that a step checks. The checks change nothing.

1. Three nodes, one per zone (step 1).
2. The StorageCluster and its zone failure domain (steps 2 and 3).
3. Encryption at rest and in transit (steps 4 and 5).
4. The NFS storage class (step 6).
5. OpenShift Virtualization (step 7).
6. MTV (step 8).
7. The Transit Gateway connection and the VMs (step 9).

## Before you begin

- You finished chapters [31](31-prepare-the-tools-and-variables-for-a-multi-zone-cluster.md) to [37](37-connect-to-transit-gateway-and-set-the-default-storage-class.md). Chapter 37 is the last build chapter. [Create and manage OpenShift Virtualization VMs with virtctl](../common/create-and-manage-a-vm-with-virtctl.md) creates the VM that step 9 looks for.
- `oc` is signed in, and `TGW_ID` is set.

## Terms used in this tutorial

- **Failure domain:** the unit in which ODF keeps one copy of the data. Here it is the zone.
- **Encryption at rest:** ODF encrypts the OSD volumes with a key from Key Protect.
- **Encryption in transit:** ODF encrypts Ceph traffic between its daemons with msgr2 secure mode.
- **Ceph tools pod:** the pod `rook-ceph-tools`, which runs `ceph` commands.
- **CephNFS:** the Ceph NFS server behind the NFS storage class.
- **VMI:** a virtual machine instance, the running copy of a VM.

## Step 1: Check the cluster and the nodes

Three bare metal nodes exist, one in each zone, and the cluster version is reported.

```bash
oc get nodes -o wide
oc get nodes -L topology.kubernetes.io/zone
oc get clusterversion
```

The second command shows one node in each of `us-south-1`, `us-south-2` and `us-south-3`.

## Step 2: Check the ODF storage

The StorageCluster exists and the ODF storage classes are listed.

```bash
oc get storagecluster -n openshift-storage
oc get storageclass | grep -E 'ocs|noobaa'
```

## Step 3: Check the zone failure domains

ODF uses zone failure domains, not rack failure domains.

```bash
oc get storagecluster ocs-storagecluster -n openshift-storage -o yaml | grep failureDomain
```

The value is `zone`. [Check the zone layout of an OpenShift Virtualization cluster](../common/verify-the-zone-layout.md) lists the OSDs of each zone as well.

## Step 4: Check encryption at rest

The secret with the Key Protect credentials exists, and the StorageCluster has an encryption section.

```bash
oc get secret ibm-kp-secret -n openshift-storage
oc get storagecluster ocs-storagecluster -n openshift-storage -o yaml | grep -A10 encryption
```

## Step 5: Check encryption in transit

The StorageCluster has a `network` section, and the Ceph configuration holds the `ms_` (messenger) settings of msgr2 secure mode.

```bash
oc get storagecluster ocs-storagecluster -n openshift-storage -o yaml | grep -A5 network
TOOLS_POD=$(oc get pods -n openshift-storage -l app=rook-ceph-tools -o name | head -1)
oc -n openshift-storage exec -it $TOOLS_POD -- ceph config dump | grep ms_
```

## Step 6: Check the NFS storage class

The CephNFS server runs and the NFS storage class exists.

```bash
oc get cephnfs -n openshift-storage
oc get storageclass ocs-storagecluster-ceph-nfs
```

## Step 7: Check OpenShift Virtualization

The operator CSV and the HyperConverged resource exist in `openshift-cnv`.

```bash
oc get csv -n openshift-cnv
oc get hyperconverged -n openshift-cnv
```

## Step 8: Check MTV

The MTV operator CSV and the ForkliftController resource exist in `openshift-mtv`.

```bash
oc get csv -n openshift-mtv
oc get forkliftcontroller -n openshift-mtv
```

## Step 9: Check the Transit Gateway and the VMs

The connection from chapter 37 is listed on the gateway, and the VMs and VM instances of all namespaces are listed.

```bash
ibmcloud tg connections "$TGW_ID"

oc get vms -A
oc get vmis -A
```

## Next steps

To add capacity, follow [Add bare metal workers to a ROKS-V or ROVS cluster](../common/add-bare-metal-workers-to-a-cluster.md). If a check fails, use [Why does ODF fail in my multi-zone ROKS-V cluster?](39-troubleshoot-a-multi-zone-roks-v-cluster.md). To remove everything, use [Clean up a multi-zone ROKS-V deployment](40-clean-up-a-multi-zone-roks-v-deployment.md).

## Where these come from

- [IBM Cloud: deploying ODF on VPC clusters](https://cloud.ibm.com/docs/openshift?topic=openshift-deploy-odf-vpc)
- [Red Hat OpenShift Data Foundation documentation](https://docs.redhat.com/en/documentation/red_hat_openshift_data_foundation)
- [Red Hat OpenShift Virtualization documentation](https://docs.redhat.com/en/documentation/openshift_container_platform/4.20/html/virtualization/index)
