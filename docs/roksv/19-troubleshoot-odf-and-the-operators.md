# Why is the ODF storage on my ROKS-V cluster not ready?

The ODF StorageCluster stays unready, OSD prepare pods stay Pending, or NooBaa restarts in a loop. This page shows how to find the cause and fix it.

![The four symptoms in the namespace openshift-storage: a StorageCluster that is not ready, OSD prepare pods that stay Pending, a NooBaa pod that restarts with NON_EXISTING_ROOT_KEY, and a doubtful ibm-kp-secret. The OSD size must match the localblock volumes, and the secret must hold the Key Protect key.](images/19-troubleshoot-odf-and-the-operators.drawio.svg)

[Download the editable diagram](images/19-troubleshoot-odf-and-the-operators.drawio.svg) to open and edit it in draw.io. Bold labels are where the symptoms show. Grey labels are where the causes sit.

1. The StorageCluster phase is not ready.
2. The OSD prepare pods stay `Pending`.
3. The NooBaa pod restarts in a loop.
4. The Key Protect secret `ibm-kp-secret` is in doubt.

## What's happening

You see one of these on a ROKS-V cluster after you enable the ODF add-on:

- `oc get storagecluster -n openshift-storage` shows a phase other than ready.
- OSD prepare pods in `openshift-storage` stay `Pending`, and the OSD PVCs stay pending.
- The NooBaa pod is in `CrashLoopBackOff`, and its log contains the error `NON_EXISTING_ROOT_KEY`.
- You want to confirm that the Key Protect secret is correct.

## Why it's happening

| Symptom | Cause |
|---|---|
| OSD prepare pods stay `Pending` | The `osdSize` parameter does not match the real size of the volumes from the `localblock` storage class. A 3.2 TB drive provisions as a volume of about `2980Gi`, because decimal terabytes convert to binary gibibytes. |
| NooBaa shows `NON_EXISTING_ROOT_KEY` | A fresh ODF installation with KMS encryption can make NooBaa crash with this error. |
| Key Protect secret in doubt | ODF encryption reads the secret `ibm-kp-secret`. The secret can be missing, or lack one of its two keys. |

The StorageCluster is also unready while any of its parts is unready, so start by finding the failing part.

## How to fix it

### Find which part is failing

Read the StorageCluster phase and conditions, then Ceph's health. `jq` formats the conditions. The Ceph tools pod runs Ceph commands, so enable it if it is missing.

```bash
oc get storagecluster -n openshift-storage

oc get storagecluster ocs-storagecluster -n openshift-storage -o json | \
  jq '.status.conditions[] | {type, status, reason, message}'

oc get storagecluster ocs-storagecluster -n openshift-storage -o jsonpath='{.status.phase}{"\n"}'

oc get cephcluster -n openshift-storage -o jsonpath='{.items[0].status.ceph.health}{"\n"}'
oc get cephcluster -n openshift-storage -o jsonpath='{.items[0].status.phase}{"\n"}'

oc patch OCSInitialization ocsinit -n openshift-storage --type json \
  --patch '[{ "op": "replace", "path": "/spec/enableCephTools", "value": true }]'

TOOLS_POD=$(oc get pods -n openshift-storage -l app=rook-ceph-tools -o name | head -1)
oc -n openshift-storage exec -it $TOOLS_POD -- ceph status
oc -n openshift-storage exec -it $TOOLS_POD -- ceph osd tree
oc -n openshift-storage exec -it $TOOLS_POD -- ceph df
```

The conditions list each problem with its reason and message. The Ceph commands show the health, the OSD tree and the capacity.

### Fix OSD prepare pods that stay Pending

Compare the PV sizes with `osdSize`. Confirm the real size with `oc get pv | grep localblock`. If `osdSize` is wrong, patch the StorageCluster. The example sets `2980Gi`, the size of a 3.2 TB drive.

```bash
oc get pods -n openshift-storage | grep osd-prepare
oc get pvc -n openshift-storage | grep osd
oc get pv | grep localblock

oc patch storagecluster ocs-storagecluster -n openshift-storage --type json \
  --patch '[{"op": "replace", "path": "/spec/storageDeviceSets/0/dataPVCTemplate/spec/resources/requests/storage", "value": "2980Gi"}]'

watch "oc get pods -n openshift-storage | grep osd"
```

The OSD pods start after the patch. To check them, list the OSD pods, count them and read the log of one:

```bash
oc get pods -n openshift-storage | grep -E 'osd-[0-9]+-'
oc get pods -n openshift-storage -l app=rook-ceph-osd --no-headers | wc -l
oc logs -n openshift-storage $(oc get pods -n openshift-storage -l app=rook-ceph-osd -o name | head -1)
```

### Fix NooBaa in CrashLoopBackOff with a KMS error

First look at the pod, its log, its phase and its conditions.

```bash
oc get pods -n openshift-storage | grep noobaa
oc logs noobaa-core-0 -n openshift-storage -c core --tail=100
oc get noobaa -n openshift-storage -o jsonpath='{.items[0].status.phase}{"\n"}'
oc get noobaa noobaa -n openshift-storage -o yaml | grep -A30 'status:'
```

Then choose one of two fixes. Option 1 resets NooBaa when you need object storage. The cleanup policy lets the operator delete NooBaa. If a webhook blocks the delete, force it, and if it is still blocked, remove the finalizers.

```bash
oc patch noobaa noobaa -n openshift-storage --type merge \
  --patch '{"spec":{"cleanupPolicy":{"confirmation":"yes-really-destroy-noobaa"}}}'

oc delete noobaa noobaa -n openshift-storage --force --grace-period=0

oc patch noobaa noobaa -n openshift-storage --type json \
  --patch '[{"op": "remove", "path": "/metadata/finalizers"}]'
oc delete noobaa noobaa -n openshift-storage
```

Option 2 disables NooBaa when you need only block and file storage. The patch tells the StorageCluster to ignore NooBaa, and the scale command stops the crashing pod.

```bash
oc patch storagecluster ocs-storagecluster -n openshift-storage --type merge \
  --patch '{"spec":{"multiCloudGateway":{"reconcileStrategy":"ignore"}}}'

oc scale statefulset noobaa-core -n openshift-storage --replicas=0

oc get storagecluster -n openshift-storage
```

After option 2 the StorageCluster moves to ready.

### Check and recreate the KMS secret

Check that the secret exists and has the two keys `IBM_KP_SERVICE_API_KEY` and `IBM_KP_CUSTOMER_ROOT_KEY`. If not, delete it and create it again from the Service ID API key (`KP_SERVICE_API_KEY`) and the root key ID.

```bash
oc get secret ibm-kp-secret -n openshift-storage
oc get secret ibm-kp-secret -n openshift-storage -o jsonpath='{.data}' | jq 'keys'

oc delete secret ibm-kp-secret -n openshift-storage

oc create secret generic ibm-kp-secret -n openshift-storage \
  --from-literal=IBM_KP_SERVICE_API_KEY="${KP_SERVICE_API_KEY:?Set KP_SERVICE_API_KEY}" \
  --from-literal=IBM_KP_CUSTOMER_ROOT_KEY="$KP_ROOT_KEY_ID"
```

### Read the events and the operator pods

Events show the last errors in the namespace. The operator pods and their logs show why ODF does not progress.

```bash
oc get events -n openshift-storage --sort-by='.lastTimestamp' | tail -30
oc get events -n openshift-storage -w
oc get events -n openshift-storage --field-selector type=Warning

oc get pods -n openshift-storage | grep -E 'operator|mon|mgr|mds|rgw'
oc logs -n openshift-storage $(oc get pods -n openshift-storage -l app=ocs-operator -o name) --tail=50
oc logs -n openshift-storage $(oc get pods -n openshift-storage -l app=rook-ceph-operator -o name) --tail=50
```

The first command prints the last 30 events. The second watches new events. The third shows only warnings.

## Related pages

- [Enable ODF on local NVMe storage in a ROKS-V cluster](13-enable-odf-on-local-nvme.md) creates the secret and sets `osdSize`.
- [Choose an ODF storage class for VMs](../common/choose-an-odf-storage-class-for-vms.md) explains the drive and OSD sizes.

## Where these come from

- [IBM Cloud: deploying ODF on VPC clusters](https://cloud.ibm.com/docs/openshift?topic=openshift-deploy-odf-vpc)
- [Red Hat OpenShift Data Foundation documentation](https://docs.redhat.com/en/documentation/red_hat_openshift_data_foundation)
- [IBM Cloud Key Protect](https://cloud.ibm.com/docs/key-protect)
