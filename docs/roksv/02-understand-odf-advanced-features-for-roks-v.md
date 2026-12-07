# Understand ODF advanced features for ROKS-V clusters

ODF on a ROKS-V cluster offers three encryption layers, four replication modes, a single replica pool, NFS and S3 storage. This page says when to use each.

This is a reference page with no steps, except the commands that switch the single replica pool on and off. Later chapters set these features when they enable ODF: [Enable ODF on local NVMe](13-enable-odf-on-local-nvme.md) and [Verify ODF and add object and file storage](14-verify-odf-and-add-object-and-file-storage.md).

![The ODF features that this page describes: encryption at rest and in transit, replication, the single replica pool, NFS storage and NooBaa object storage. ODF stores data on OSDs on the local NVMe drives.](images/02-understand-odf-advanced-features-for-roks-v.drawio.svg)

[Download the editable diagram](images/02-understand-odf-advanced-features-for-roks-v.drawio.svg) to open and edit it in draw.io. Bold labels are the features. The grey label is the OSDs, which the features share.

1. Encryption at rest with a Key Protect root key, and encryption in transit with Ceph msgr2.
2. Replication, three replicas by default.
3. The single replica pool, which has no redundancy.
4. The NFS storage class, switched on with `enableNFS`.
5. Object storage with NooBaa.

## Terms used on this page

- **ODF (OpenShift Data Foundation):** replicated storage built on Ceph, using the local NVMe drives of the workers.
- **KMS (key management service):** here, IBM Key Protect, which holds the root key that encrypts the storage.
- **msgr2:** the second version of the Ceph messenger protocol. Its secure mode encrypts all data on the network between Ceph daemons.
- **Replica:** one copy of a block of data. ODF keeps 3 replicas by default.
- **Failure domain:** the unit across which Ceph spreads replicas. Single-zone IBM Cloud clusters use racks.
- **Ceph device class:** the label of a drive type in Ceph, such as `ssd`, `hdd` or `nvme`.
- **Arbiter:** a small extra node that provides quorum in a stretch cluster.
- **Stretch cluster:** one Ceph cluster spread over two sites, with an arbiter at a third.
- **NooBaa / MCG:** the Multicloud Object Gateway of ODF. It provides S3-compatible object storage.
- **Object Bucket Claim (OBC):** a request for an object bucket, in the same way that a PVC requests a volume.

## Encryption options

ODF encrypts data in three layers. Each layer has its own setting.

| Encryption type | Description | Configuration |
|---|---|---|
| Cluster encryption | Encrypts OSD volumes (data at rest) | `clusterEncryption=true`, with a KMS |
| Volume encryption | Encrypts each PVC, for applications | `encryptionAtRestEnabled=true` |
| Encryption in transit | Encrypts all network traffic (msgr2) | `network.connections.encryption.enabled=true` |

[Choose an ODF storage class for VMs](../common/choose-an-odf-storage-class-for-vms.md) covers the per-volume class `ocs-storagecluster-ceph-rbd-encrypted`.

## Replication options

| Mode | Parameter | Description | Use case |
|---|---|---|---|
| 3-way replication (default) | None | Data is replicated across 3 failure domains | Production workloads |
| Single replica pool | `addSingleReplicaPool=true` | No redundancy: 1 copy | Scratch and ephemeral data only |
| 2-way plus arbiter | Stretch cluster configuration | 2 data copies and an arbiter for quorum | Metro stretch clusters |
| Flexible scaling | Auto-detected | Add 1 node at a time, not by zone | Single-zone deployments |

The 2-way mode with an arbiter needs a stretch cluster configuration. This guide set does not cover it.

## Single replica pool

A single replica pool gives storage with **no redundancy**. Data is lost if any OSD fails. Use it only for scratch or ephemeral data that you can recreate, where performance matters more than durability.

| Use case | Single replica? | Reason |
|---|---|---|
| VM boot disks | No | Data loss means the VM is gone |
| Application data | No | Data loss is not acceptable |
| Scratch and temporary space | Yes | Can be recreated |
| Build artifacts | Yes | Can be rebuilt |
| Cache data | Yes | Ephemeral by nature |

| Replication | Usable capacity | Fault tolerance |
|---|---|---|
| 3-way (default) | Raw divided by 3 | Survives 2 failures |
| Single replica | Raw divided by 1 (3 times more) | None |

### Enable the single replica pool

The add-on update command does not accept `--param` for this setting, so patch the StorageCluster instead. The patch sets `cephNonResilientPools` to enabled.

```bash
oc patch storagecluster ocs-storagecluster -n openshift-storage --type merge \
  --patch '{"spec":{"managedResources":{"cephNonResilientPools":{"enable":true}}}}'
```

Check that it is enabled, then look for the new storage class. The class can take a minute to appear.

```bash
oc get storagecluster ocs-storagecluster -n openshift-storage -o yaml | grep -A5 cephNonResilientPools
oc get sc | grep non-resilient
```

The command creates the class `ocs-storagecluster-ceph-non-resilient-rbd`.

### Single replica pools fail with a rack failure domain

Single replica pools (`cephNonResilientPools`) do not work with rack-based failure domains. The feature creates one pool per rack and uses the rack names, such as `rack0` and `rack1`, as device classes. Ceph device classes are normally `ssd`, `hdd` or `nvme`, not rack names. If pools show the state `Failure` with the error `device class rack0 does not exist`, disable the feature and delete the failing pools:

```bash
oc patch storagecluster ocs-storagecluster -n openshift-storage --type merge \
  --patch '{"spec":{"managedResources":{"cephNonResilientPools":{"enable":false}}}}'
```

```bash
oc delete cephblockpool -n openshift-storage -l ceph.rook.io/non-resilient-pool=true
```

## NFS storage

NFS exports serve legacy applications that need NFS mounts. After you enable NFS in the StorageCluster, create PVCs with the `ocs-storagecluster-ceph-nfs` storage class. The `enableNFS` add-on parameter turns it on.

## Object storage (NooBaa and MCG)

The Multicloud Object Gateway provides S3-compatible object storage. It has three concepts:

- **Backing stores:** S3-compatible back ends, such as IBM Cloud Object Storage or AWS S3.
- **Bucket classes:** rules for data placement and tiering.
- **Object Bucket Claims:** requests for object storage buckets by applications.

## Next steps

Continue with [Prepare tools and sign in for a ROKS-V deployment](03-prepare-tools-and-sign-in-for-roks-v.md).

## Where these come from

- [ODF encryption in transit](https://docs.redhat.com/en/documentation/red_hat_openshift_data_foundation/4.18/html/managing_and_allocating_storage_resources/enabling-and-disabling-encryption-in-transit-post-deployment_rhodf)
- [ODF NFS storage](https://docs.redhat.com/en/documentation/red_hat_openshift_data_foundation/4.19/html/managing_and_allocating_storage_resources/creating-exports-using-nfs_rhodf)
- [ODF security considerations](https://docs.redhat.com/en/documentation/red_hat_openshift_data_foundation/4.12/html/planning_your_deployment/security-considerations_rhodf)
- [Replica 2 data availability](https://access.redhat.com/articles/6976064)
- [Ceph msgr2 protocol](https://docs.ceph.com/en/latest/dev/msgr2/)
