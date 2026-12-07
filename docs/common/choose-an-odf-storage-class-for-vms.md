# Choose an ODF storage class for OpenShift Virtualization VMs

VM disks on OpenShift Data Foundation use the `ocs-storagecluster-ceph-rbd-virtualization` class. This page also turns NVMe drive counts into usable capacity.

This page applies to both ROKS-V (the self-managed path) and ROVS (the managed service). It is a reference page: it has no steps that build anything, only commands that check your cluster.

By the end of this page you will know:

- which ODF storage class each kind of workload uses, and why VM disks use the virtualization class;
- what the `krbd:rxbounce` option does and how to confirm that a class has it;
- how to make the virtualization class the default class (ROKS-V);
- how to turn drive size, drives per node and node count into usable capacity.

![ODF on local NVMe offers four storage classes, one for each kind of workload: ocs-storagecluster-ceph-rbd-virtualization for VM disks, ceph-rbd for container apps, cephfs for shared files and ceph-nfs for legacy NFS apps.](images/choose-an-odf-storage-class-for-vms.drawio.svg)

[Download the editable diagram](images/choose-an-odf-storage-class-for-vms.drawio.svg) to open it in draw.io. The bold label is the class that VM disks use; the other classes are in grey.

1. The class for VM disks. It sets the krbd:rxbounce map option.

## Terms used on this page

- **ODF (OpenShift Data Foundation):** the storage layer built on Ceph. It turns the local NVMe drives of the bare metal workers into replicated block, file, NFS and object storage.
- **OSD (object storage daemon):** the Ceph process that owns one drive. ODF starts one OSD for each drive that you give it.
- **`osdSize`:** the size of the persistent volume (PV) that backs one OSD. All OSDs must be the same size, because ODF requires homogeneous disks.
- **`numOfOsd`:** the number of OSDs that ODF starts on each node.
- **`localblock`:** the storage class of the local PVs that sit under the OSDs. It is internal to ODF.
- **RBD (RADOS block device):** Ceph block storage. The classes named `ceph-rbd` provide it.
- **`krbd:rxbounce`:** a map option of the kernel RBD client (`mapOptions`). The virtualization storage class sets it to prevent CRC (checksum) and signature errors that certain VM I/O patterns cause.
- **Failure domain:** the unit that Ceph keeps copies apart in: a rack for a single-zone cluster, a zone for a multi-zone cluster.
- **Replication:** ODF keeps three copies of each block, each in a different failure domain.

## Storage classes that ODF creates

ODF creates several storage classes. The table lists each one with its type, its access modes, its encryption and what it is for. Every ODF class is covered by the cluster encryption that you set when you enable the add-on.

| Storage class | Type | Access modes | Encryption | Use |
|---|---|---|---|---|
| `localblock` | Local NVMe | RWO | Not applicable | ODF internal (OSDs) |
| `ocs-storagecluster-ceph-rbd` | Block (RBD) | RWO | Cluster | General containerized workloads |
| `ocs-storagecluster-ceph-rbd-virtualization` | Block (RBD) | RWO | Cluster | **Virtual machines** |
| `ocs-storagecluster-ceph-rbd-encrypted` | Block (RBD) | RWO | Cluster and LUKS | Sensitive data |
| `ocs-storagecluster-ceph-non-resilient-rbd` | Block (RBD) | RWO | Cluster | Scratch and temporary data, no redundancy |
| `ocs-storagecluster-cephfs` | File (CephFS) | RWO and RWX | Cluster | Shared filesystem for several pods |
| `ocs-storagecluster-ceph-nfs` | NFS over CephFS | RWO and RWX | Cluster | Legacy apps that need NFS mounts |
| `openshift-storage.noobaa.io` | S3 object | Not applicable | Not applicable | Object buckets (NooBaa, the Multicloud Object Gateway) |

The classes `ocs-storagecluster-ceph-non-resilient-rbd` and `ocs-storagecluster-ceph-nfs` exist only after you enable them. [ODF advanced features for ROKS-V](../roksv/02-understand-odf-advanced-features-for-roks-v.md) explains both.

### Which class each workload uses

| Workload | Storage class | Reason |
|---|---|---|
| Linux VMs | `ocs-storagecluster-ceph-rbd-virtualization` | The class made for VM disks |
| Windows VMs | `ocs-storagecluster-ceph-rbd-virtualization` | Critical: prevents CRC errors |
| Container apps (RWO) | `ocs-storagecluster-ceph-rbd` | Standard block storage |
| Encrypted volumes | `ocs-storagecluster-ceph-rbd-encrypted` | Per-volume encryption at rest |
| Shared storage (RWX) | `ocs-storagecluster-cephfs` | Several pods need access |
| Legacy NFS apps | `ocs-storagecluster-ceph-nfs` | Apps that need the NFS protocol |

## Why VM disks use the virtualization class

The virtualization class sets `mapOptions: "krbd:rxbounce"`. The option prevents CRC and signature errors that certain VM I/O patterns cause. Windows VMs are the critical case: without the option, re-transmissions can saturate the network, degrade the cluster and cause service outages. The option has no performance penalty. Using the standard `ocs-storagecluster-ceph-rbd` class for VM disks can cause intermittent data integrity issues under load.

The class is defined like this:

```yaml
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: ocs-storagecluster-ceph-rbd-virtualization
parameters:
  mounter: rbd
  mapOptions: "krbd:rxbounce"
provisioner: openshift-storage.rbd.csi.ceph.com
```

On ROVS the class is present from cluster creation, because the `openshift-virtualization` add-on provisions ODF on local NVMe storage. On ROKS-V the class appears when ODF is enabled in [Enable ODF on local NVMe](../roksv/13-enable-odf-on-local-nvme.md).

### Check the classes on your cluster

List the ODF classes, then print the parameters of the standard and the virtualization RBD class.

```bash
oc get sc | grep ocs

echo "=== Standard RBD ==="
oc get sc ocs-storagecluster-ceph-rbd -o jsonpath='{.parameters}' | jq .

echo "=== Virtualization RBD ==="
oc get sc ocs-storagecluster-ceph-rbd-virtualization -o jsonpath='{.parameters}' | jq .
```

The virtualization class lists `krbd:rxbounce` under `mapOptions`. The standard class does not.

## Per-volume encryption with `ocs-storagecluster-ceph-rbd-encrypted`

This class encrypts each volume with LUKS (Linux Unified Key Setup). It is separate from cluster-wide OSD encryption, and adds to it:

| Encryption layer | Storage class | Scope |
|---|---|---|
| Cluster encryption | All ODF classes | Encrypts all OSD volumes (set when the add-on is enabled) |
| Per-volume encryption | `*-encrypted` | Extra encryption of each PVC with LUKS |

Per-volume encryption fits these cases:

- compliance rules that require per-tenant encryption keys;
- multi-tenant environments where data isolation is critical;
- applications that need their own encryption keys.

Per-volume encryption adds a small performance overhead compared with unencrypted volumes. For most VM workloads, cluster-level encryption through the key management service is enough.

Check the class and create an encrypted PVC:

```bash
oc get sc ocs-storagecluster-ceph-rbd-encrypted -o yaml | grep -A5 parameters

cat << 'EOF' | oc apply -f -
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: encrypted-pvc
  namespace: default
spec:
  accessModes:
    - ReadWriteOnce
  resources:
    requests:
      storage: 10Gi
  storageClassName: ocs-storagecluster-ceph-rbd-encrypted
EOF
```

## Make the virtualization class the default (ROKS-V)

A default class applies to every PVC and DataVolume that names no class. Making the virtualization class the default means VMs and DataVolumes use it even when they do not name it. First remove the default annotation from every class, then set it on the virtualization class, then check.

```bash
oc get sc -o name | xargs -I {} oc patch {} -p '{"metadata":{"annotations":{"storageclass.kubernetes.io/is-default-class":"false"}}}'

oc patch sc ocs-storagecluster-ceph-rbd-virtualization -p '{"metadata":{"annotations":{"storageclass.kubernetes.io/is-default-class":"true"}}}'

oc get sc | grep default
```

The output marks the class as the default:

```text
ocs-storagecluster-ceph-rbd-virtualization (default)   openshift-storage.rbd.csi.ceph.com   Delete   Immediate   true    ...
```

## Work out usable capacity

ODF keeps 3 copies of each block by default, so usable capacity is one third of raw capacity:

```text
Usable capacity = (osdSize x numOfOsd x number_of_nodes) / 3
```

Two inputs come from the hardware:

| Parameter | Value | Explanation |
|---|---|---|
| `osdSize` | The size of the PV that you observe, in binary GiB. `2980Gi` for a 3.2 TB drive. | Decimal TB convert to binary GiB, so a 3.2 TB NVMe drive provisions as a PV of about 2980 GiB. |
| `numOfOsd` | `1` up to the number of drives per node | Start with 1 and scale up as needed. A flavor with 8 drives takes up to 8. |

Read the real PV size after ODF is enabled, and set `osdSize` to it:

```bash
oc get pv | grep localblock
```

The `osdSize` and `numOfOsd` defaults in the ROKS-V guide were sized for the `bx2d.metal.96x384` flavor (8 x 3.2 TB NVMe). Another flavor has a different drive count and size. Confirm the drives of your flavor with `ibmcloud is bare-metal-server-profile <profile-name>` and with `oc debug node`, and confirm the PV size with `oc get pv | grep localblock`, before you fix `osdSize` and `numOfOsd`.

### Worked examples

| Cluster | Calculation | Usable |
|---|---|---|
| 3 nodes, `numOfOsd`=1 | (2980 GiB x 1 x 3) / 3 | about 2.9 TiB |
| 3 nodes, `numOfOsd`=4 | (2980 GiB x 4 x 3) / 3 | about 11.6 TiB |
| 3 nodes (1 per zone), `numOfOsd`=8 | (2980 GiB x 8 x 3) / 3 = 23,840 GiB | about 23.3 TiB |
| 6 nodes (2 per zone), `numOfOsd`=8 | (2980 GiB x 8 x 6) / 3 | about 46.6 TiB |
| 9 nodes (3 per zone), `numOfOsd`=8 | (2980 GiB x 8 x 9) / 3 = 71,520 GiB | about 69.8 TiB |

### Capacity on a multi-zone cluster

A multi-zone cluster uses zone failure domains: each zone holds one copy of the data. The smallest zone limits capacity, so every zone needs the same number of workers. A single-zone cluster uses rack failure domains: 3 copies spread across racks. Both layouts survive the loss of one failure domain. The single-zone layout survives a rack failure, and the multi-zone layout survives a full zone failure.

## Next steps

- ROKS-V: [Enable ODF on local NVMe](../roksv/13-enable-odf-on-local-nvme.md) sets `osdSize` and `numOfOsd`.
- Create a VM on this class: [Create and manage OpenShift Virtualization VMs with virtctl](create-and-manage-a-vm-with-virtctl.md).
- ROVS: [ROVS guide index](../rovs/index.md).

## Where these come from

- [Red Hat OpenShift Virtualization storage](https://docs.redhat.com/en/documentation/openshift_container_platform/4.20/html/virtualization/storage)
- [IBM Cloud ODF deployment](https://cloud.ibm.com/docs/openshift?topic=openshift-deploy-odf-vpc)
- [IBM Cloud bare metal profiles](https://cloud.ibm.com/docs/vpc?topic=vpc-bare-metal-servers-profile)
- [ODF scaling for bare metal](https://docs.redhat.com/en/documentation/red_hat_openshift_data_foundation/4.17/html/scaling_storage/scaling_storage_of_bare_metal_openshift_data_foundation_cluster)
- [ODF security considerations](https://docs.redhat.com/en/documentation/red_hat_openshift_data_foundation/4.12/html/planning_your_deployment/security-considerations_rhodf)
