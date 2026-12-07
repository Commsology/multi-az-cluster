# Connect ROKS-V to Transit Gateway and set the default class

Connect the VPC of the cluster to a Transit Gateway, then make the ODF virtualization storage class the default so that new VM disks use it.

By the end of this tutorial you will have:

- a connection `ocp-virt-mz-tgw-conn` from the VPC `ocp-virt-mz-vpc` to your Transit Gateway;
- `ocs-storagecluster-ceph-rbd-virtualization` as the only default storage class of the cluster.

![The VPC ocp-virt-mz-vpc connects to an existing Transit Gateway through the connection ocp-virt-mz-tgw-conn. In the cluster, the storage class ocs-storagecluster-ceph-rbd-virtualization is the default.](images/37-connect-to-transit-gateway-and-set-the-default-storage-class.drawio.svg)

[Download the editable diagram](images/37-connect-to-transit-gateway-and-set-the-default-storage-class.drawio.svg) to open it in draw.io. Bold labels with a number are created in this chapter. Grey labels were built in earlier chapters or exist already.

1. The Transit Gateway connection to the VPC (steps 1 to 3).
2. The default storage class (steps 4 to 6).

## Before you begin

- You finished [Install OpenShift Virtualization and MTV on a ROKS-V cluster](36-install-openshift-virtualization-and-mtv-on-a-multi-zone-cluster.md). ODF is `Ready` and the storage class `ocs-storagecluster-ceph-rbd-virtualization` exists.
- `TGW_ID` in the variable block holds the ID of your Transit Gateway, and `VPC_CRN` holds the CRN of the VPC.
- The subnet CIDRs `10.20.10.0/24`, `10.20.20.0/24` and `10.20.30.0/24` do not overlap with any other VPC on the same Transit Gateway.

## Terms used in this tutorial

- **Transit Gateway:** an IBM Cloud service that connects VPCs to each other and to on-premises networks. This chapter connects to one that already exists.
- **Connection:** the link between a Transit Gateway and one network. This one has the network type `vpc`.
- **Default storage class:** the class that a PVC gets when it names none. A cluster has at most one.
- **`storageclass.kubernetes.io/is-default-class`:** the annotation that marks a default class.

## Step 1: Create the Transit Gateway connection

Create a connection of network type `vpc` that points at the CRN of the VPC. The connection can take a few minutes to become active.

```bash
TGW_CONN_NAME="${NAME_PREFIX}-tgw-conn"

log "Creating Transit Gateway connection: ${TGW_CONN_NAME}"
ibmcloud tg connection-create "$TGW_ID" \
  --name "$TGW_CONN_NAME" \
  --network-type vpc \
  --network-id "$VPC_CRN"

log "Transit Gateway connection created"
```

The last line prints `Transit Gateway connection created`.

## Step 2: List the connections of the Transit Gateway

List every connection on the gateway. The VPC connection is among them.

```bash
ibmcloud tg connections "$TGW_ID"
```

Look for `ocp-virt-mz-tgw-conn` in the list.

## Step 3: Check the new connection

Show the connection by name. Run the command again until the connection is active.

```bash
ibmcloud tg connection "$TGW_ID" "$TGW_CONN_NAME"
```

Look at the status of `ocp-virt-mz-tgw-conn`.

## Step 4: Remove the default mark from every storage class

A cluster has at most one default class. Set the annotation `is-default-class` to `false` on every storage class first.

```bash
oc get sc -o name | xargs -I {} oc patch {} -p '{"metadata":{"annotations":{"storageclass.kubernetes.io/is-default-class":"false"}}}'
```

## Step 5: Make the virtualization class the default

Set the annotation to `true` on `ocs-storagecluster-ceph-rbd-virtualization`. This class includes the `krbd:rxbounce` option that VM disks need.

```bash
oc patch sc ocs-storagecluster-ceph-rbd-virtualization -p '{"metadata":{"annotations":{"storageclass.kubernetes.io/is-default-class":"true"}}}'
```

## Step 6: Check the default

List the storage classes and look for `(default)`.

```bash
oc get sc | grep default
```

```text
ocs-storagecluster-ceph-rbd-virtualization (default)   openshift-storage.rbd.csi.ceph.com   Delete   Immediate   true   ...
```

## Next steps

[Create and manage OpenShift Virtualization VMs with virtctl](../common/create-and-manage-a-vm-with-virtctl.md) installs `virtctl` and creates the first VM. [Verify a multi-zone ROKS-V deployment](38-verify-a-multi-zone-roks-v-deployment.md) checks the whole build.

## Where these come from

- [IBM Cloud Transit Gateway](https://cloud.ibm.com/docs/transit-gateway)
