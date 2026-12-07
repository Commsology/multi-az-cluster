# Why does ODF fail in my multi-zone ROKS-V cluster?

ODF checks in a multi-zone ROKS-V cluster match the single-zone ones, except for the zone failure domain, NooBaa switched off and single replica pools.

This page lists the multi-zone differences and sends you to the shared troubleshooting steps for the rest.

![In the namespace openshift-storage of the cluster, three objects differ from a single-zone cluster: the StorageCluster failure domain, the NooBaa gateway and the single replica pool.](images/39-troubleshoot-a-multi-zone-roks-v-cluster.drawio.svg)

[Download the editable diagram](images/39-troubleshoot-a-multi-zone-roks-v-cluster.drawio.svg) to open it in draw.io. Bold labels with a number are the three multi-zone differences.

1. The StorageCluster takes its failure domain from the node zone labels.
2. NooBaa is skipped because VMs need no object storage.
3. The single replica pool stays off.

## What's happening

A multi-zone cluster uses a zone failure domain, and the variable block of [chapter 31](31-prepare-the-tools-and-variables-for-a-multi-zone-cluster.md) turns NooBaa and the single replica pool off. Three problems follow from that setup.

## Why it's happening

- **Failure domain.** ODF picks its failure domain from the node topology labels. A cluster created with workers in three zones gets `zone`.
- **NooBaa.** NooBaa (the MCG object gateway) can crash with `NON_EXISTING_ROOT_KEY` on a fresh ODF install with a KMS. `IGNORE_NOOBAA="true"` skips it, because VM workloads do not need object storage.
- **Single replica pool.** The feature `addSingleReplicaPool=true` tries to create one pool for each zone. That can fail with zone failure domains, so the variable block sets it to `false`.

## How to fix it

### Use the shared checks for everything else

[Troubleshoot ODF and the operators](19-troubleshoot-odf-and-the-operators.md) gives the commands for these checks, which are the same in a multi-zone cluster. Table 1 maps each check to the command it uses.

| Check | Command it uses |
|---|---|
| StorageCluster status and conditions | `oc get storagecluster -n openshift-storage`, then `-o json` with a `jq` filter on `.status.conditions` |
| Ceph health | `oc get cephcluster -n openshift-storage -o jsonpath='{.items[0].status.ceph.health}{"\n"}'` |
| Ceph tools pod | `oc patch OCSInitialization ocsinit ...` to set `enableCephTools` to `true`, then `ceph status`, `ceph osd tree` and `ceph df` in the pod |
| OSD prepare pods stuck in `Pending` (`osdSize` does not match the PV size) | `oc get pv \| grep localblock`, then patch `storageDeviceSets/0/dataPVCTemplate` to `2980Gi` |
| Events | `oc get events -n openshift-storage --sort-by='.lastTimestamp' \| tail -30`, with `-w` or `--field-selector type=Warning` |
| KMS secret | `oc get secret ibm-kp-secret -n openshift-storage`, and recreate it with `oc create secret generic` if needed |

### Fix a NooBaa crash with NON_EXISTING_ROOT_KEY

Skip this section if you kept `ignoreNoobaa=true`. If NooBaa is enabled and crashes, read its pod and log:

```bash
oc get pods -n openshift-storage | grep noobaa
oc logs noobaa-core-0 -n openshift-storage -c core --tail=100
```

Option 1 turns NooBaa off. Use it when the cluster runs VMs only. The StorageCluster ignores NooBaa and the crashing StatefulSet scales to zero.

```bash
oc patch storagecluster ocs-storagecluster -n openshift-storage --type merge \
  --patch '{"spec":{"multiCloudGateway":{"reconcileStrategy":"ignore"}}}'
oc scale statefulset noobaa-core -n openshift-storage --replicas=0
```

Option 2 resets NooBaa. The first command sets the cleanup confirmation and the second deletes the NooBaa resource.

```bash
oc patch noobaa noobaa -n openshift-storage --type merge \
  --patch '{"spec":{"cleanupPolicy":{"confirmation":"yes-really-destroy-noobaa"}}}'
oc delete noobaa noobaa -n openshift-storage --force --grace-period=0
```

### Do not enable the single replica pool

Single replica pools (`addSingleReplicaPool=true`) may not work with zone-based failure domains. Leave `ADD_SINGLE_REPLICA_POOL` set to `false`.

### Check the failure domain

If a check shows `rack` where you expect `zone`, read the value:

```bash
oc get storagecluster ocs-storagecluster -n openshift-storage -o yaml | grep failureDomain
```

[Check the zone layout of an OpenShift Virtualization cluster](../common/verify-the-zone-layout.md) shows the expected result.

### Scale the pool the same way in every zone

Capacity is limited by the zone with the fewest nodes. [Add bare metal workers to a ROKS-V or ROVS cluster](../common/add-bare-metal-workers-to-a-cluster.md) covers resizing the worker pool with `--size-per-zone` and raising `numOfOsd`.

## Next steps

[Clean up a multi-zone ROKS-V deployment](40-clean-up-a-multi-zone-roks-v-deployment.md) removes the deployment.

## Where these come from

- [IBM Cloud: deploying ODF on VPC clusters](https://cloud.ibm.com/docs/openshift?topic=openshift-deploy-odf-vpc)
- [Red Hat OpenShift Data Foundation documentation](https://docs.redhat.com/en/documentation/red_hat_openshift_data_foundation)
