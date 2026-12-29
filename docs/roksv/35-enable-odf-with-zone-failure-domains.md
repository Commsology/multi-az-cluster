# Enable ODF with zone failure domains on a ROKS-V cluster

Store the Key Protect credentials in a secret, enable the ODF add-on on local NVMe with encryption, and check that ODF keeps one copy of the data in each zone.

By the end of this tutorial you will have:

- the secret `ibm-kp-secret` in the namespace `openshift-storage`;
- the ODF add-on running on all three workers, with 8 OSDs per node and a StorageCluster in the phase `Ready`;
- encryption at rest through Key Protect and encryption in transit through Ceph msgr2;
- the NFS storage class `ocs-storagecluster-ceph-nfs` and the VM storage class `ocs-storagecluster-ceph-rbd-virtualization`;
- a zone failure domain, with OSDs under each zone.

![On each worker of the cluster ocp-virt-mz-cluster, the ODF add-on manages 8 OSDs on local NVMe drives, one failure domain per zone. The secret ibm-kp-secret holds the Key Protect credentials that encrypt the OSD volumes.](images/35-enable-odf-with-zone-failure-domains.drawio.svg)

[Download the editable diagram](images/35-enable-odf-with-zone-failure-domains.drawio.svg) to open it in draw.io. Bold labels with a number are created in this chapter. Grey labels were built in earlier chapters.

1. The secret `ibm-kp-secret` (step 1).
2. The OSDs of each node, one per NVMe drive, in a zone failure domain (steps 3 and 4).
3. The ODF storage classes (step 6).

## Before you begin

- You finished [Create a three-zone ROKS-V cluster with the REST API](34-create-a-multi-zone-cluster-with-the-rest-api.md). `oc` is signed in and the three workers are `Ready`.
- The variable block from chapter 31 is loaded, with `ODF_VERSION`, `OSD_SIZE`, `NUM_OF_OSD` and the other ODF variables.
- The single-zone version of this procedure is in [Enable ODF on local NVMe](13-enable-odf-on-local-nvme.md). This chapter gives the multi-zone values and checks.

## Terms used in this tutorial

- **ODF:** OpenShift Data Foundation, the Ceph-based storage that runs on the workers' local NVMe drives.
- **StorageCluster:** the custom resource `ocs-storagecluster` that represents ODF. Its `phase` is `Ready` when ODF is healthy.
- **OSD:** the Ceph process that manages one NVMe drive.
- **Failure domain:** the unit in which ODF keeps one copy of the data. In a multi-zone cluster it is the zone.
- **`localblock`:** the storage class of the PVs that ODF builds from the local NVMe drives.
- **msgr2:** the Ceph messenger protocol version 2. Its secure mode encrypts Ceph traffic in transit.
- **CephNFS:** the Ceph NFS server that backs the NFS storage class.
- **NooBaa:** the ODF object storage gateway. This guide turns it off for VM workloads.

## Step 1: Create the KMS secret

ODF reads its Key Protect credentials from a Kubernetes secret. Create the namespace, base64-encode the Service ID API key (`KP_SERVICE_API_KEY`, a key with Reader access to Key Protect, not your account key) and the root key ID, and apply the secret `ibm-kp-secret`.

```bash
oc create namespace openshift-storage --dry-run=client -o yaml | oc apply -f -

KP_API_KEY_B64=$(echo -n "${KP_SERVICE_API_KEY:?Set KP_SERVICE_API_KEY to the API key of a Service ID with Reader access to Key Protect}" | base64)
KP_ROOT_KEY_B64=$(echo -n "$KP_ROOT_KEY_ID" | base64)

cat << EOF | oc apply -f -
apiVersion: v1
kind: Secret
metadata:
  name: ibm-kp-secret
  namespace: openshift-storage
type: Opaque
data:
  IBM_KP_SERVICE_API_KEY: ${KP_API_KEY_B64}
  IBM_KP_CUSTOMER_ROOT_KEY: ${KP_ROOT_KEY_B64}
EOF

oc get secret ibm-kp-secret -n openshift-storage
log "KMS secret created"
```

Check that `oc get secret` lists `ibm-kp-secret`.

## Step 2: Check the available ODF versions

The add-on version can lag behind the OpenShift version. List the versions and set `ODF_VERSION` to the latest one that supports the cluster's OpenShift version.

```bash
ibmcloud oc cluster addon versions --addon openshift-data-foundation
```

## Step 3: Enable the ODF add-on

Enable the add-on with the parameters of table 1. The values come from the variable block.

```bash
ibmcloud oc cluster addon enable openshift-data-foundation \
  -c "$CLUSTER_NAME" \
  --version "$ODF_VERSION" \
  --param "odfDeploy=true" \
  --param "osdSize=${OSD_SIZE}" \
  --param "numOfOsd=${NUM_OF_OSD}" \
  --param "osdStorageClassName=${OSD_STORAGE_CLASS}" \
  --param "autoDiscoverDevices=${AUTO_DISCOVER_DEVICES}" \
  --param "billingType=${BILLING_TYPE}" \
  --param "resourceProfile=${RESOURCE_PROFILE}" \
  --param "workerNodes=${WORKER_NODES}" \
  --param "enableNFS=${ENABLE_NFS}" \
  --param "ignoreNoobaa=${IGNORE_NOOBAA}" \
  --param "disableNoobaaLB=${DISABLE_NOOBAA_LB}" \
  --param "useCephRBDAsDefaultStorageClass=${USE_CEPH_RBD_DEFAULT}" \
  --param "addSingleReplicaPool=${ADD_SINGLE_REPLICA_POOL}" \
  --param "clusterEncryption=${CLUSTER_ENCRYPTION}" \
  --param "encryptionInTransit=${ENCRYPTION_IN_TRANSIT}" \
  --param "hpcsEncryption=${CLUSTER_ENCRYPTION}" \
  --param "hpcsSecretName=ibm-kp-secret" \
  --param "hpcsInstanceId=${KP_INSTANCE_ID}" \
  --param "hpcsServiceName=${KP_NAME}" \
  --param "hpcsBaseUrl=https://${REGION}.kms.cloud.ibm.com" \
  --param "hpcsTokenUrl=https://iam.cloud.ibm.com/oidc/token" \
  --param "taintNodes=${TAINT_NODES}"
```

| Parameter | Value | Description |
|---|---|---|
| `odfDeploy` | `true` | Deploy ODF immediately. |
| `osdSize` | `2980Gi` | Size of each OSD, which matches a 3.2 TB NVMe drive. |
| `numOfOsd` | `8` | One OSD for each of the 8 NVMe drives of a node. |
| `osdStorageClassName` | `localblock` | Use the local NVMe PVs. |
| `autoDiscoverDevices` | `true` | Discover the NVMe drives automatically. |
| `billingType` | `advanced` | The ODF billing tier. |
| `resourceProfile` | `balanced` | The resource allocation profile. |
| `workerNodes` | `all` | Deploy on all worker nodes. |
| `enableNFS` | `true` | Enable the CephNFS storage class. |
| `ignoreNoobaa` | `true` | Skip the NooBaa deployment. |
| `clusterEncryption` | `true` | Encrypt the OSD volumes at rest through the KMS. |
| `encryptionInTransit` | `true` | Encrypt all Ceph traffic with msgr2. |
| `hpcsEncryption` | `true` | Enable the KMS integration. |
| `hpcsSecretName` | `ibm-kp-secret` | The Kubernetes secret that holds the Key Protect credentials. |
| `taintNodes` | `false` | Do not taint the nodes for ODF only. |

The command also passes `disableNoobaaLB`, `useCephRBDAsDefaultStorageClass`, `addSingleReplicaPool`, `hpcsInstanceId`, `hpcsServiceName`, `hpcsBaseUrl` and `hpcsTokenUrl`. Chapter 31 explains the variables behind the first three. The `hpcs` values point ODF at your Key Protect instance, the regional Key Protect endpoint and the IAM token endpoint.

## Step 4: Wait for the StorageCluster

The ODF deployment takes 15 to 30 minutes. `wait_for_state` checks every 30 seconds, up to 120 times, until the phase is `Ready`.

```bash
log "Waiting for ODF StorageCluster to reach 'Ready'..."
wait_for_state "ODF StorageCluster" \
  "oc get storagecluster ocs-storagecluster -n openshift-storage -o jsonpath='{.status.phase}' 2>/dev/null || echo 'Pending'" \
  "Ready" 30 120

log "ODF add-on enabled and ready"
```

The last line prints `ODF add-on enabled and ready`.

## Step 5: Check encryption in transit and at rest

Read the `network` section of the StorageCluster for encryption in transit (msgr2 secure mode) and the `encryption` section for the KMS integration.

```bash
oc get storagecluster ocs-storagecluster -n openshift-storage -o yaml | grep -A5 'network:'
oc get storagecluster ocs-storagecluster -n openshift-storage -o yaml | grep -A10 encryption
```

Look at the output of the first command for the encryption-in-transit setting and at the output of the second for the settings of the KMS integration.

## Step 6: Check the NFS and virtualization storage classes

Check the CephNFS server and the storage classes. `ocs-storagecluster-ceph-rbd-virtualization` is the class for VM disks.

```bash
oc get cephnfs -n openshift-storage
oc get storageclass ocs-storagecluster-ceph-nfs
oc get storageclass ocs-storagecluster-ceph-rbd-virtualization
oc get storageclass | grep -E 'ocs|noobaa'
```

The last command lists every ODF storage class. [Choose an ODF storage class for VMs](../common/choose-an-odf-storage-class-for-vms.md) explains each one.

## Step 7: Check the zone failure domain

Read the failure domain from the StorageCluster. The value is `zone`, not `rack`.

```bash
oc get storagecluster ocs-storagecluster -n openshift-storage -o yaml | grep -A3 failureDomain
```

```text
failureDomain: zone
```

To list the OSDs of each zone with `ceph osd tree`, follow step 3 of [Check the zone layout of an OpenShift Virtualization cluster](../common/verify-the-zone-layout.md).

## Next steps

[Install OpenShift Virtualization and MTV on a multi-zone cluster](36-install-openshift-virtualization-and-mtv-on-a-multi-zone-cluster.md) installs the operators. To scale ODF, see [Add bare metal workers to a ROKS-V or ROVS cluster](../common/add-bare-metal-workers-to-a-cluster.md).

## Where these come from

- [IBM Cloud ODF deployment](https://cloud.ibm.com/docs/openshift?topic=openshift-deploy-odf-vpc)
- [ODF encryption in transit](https://docs.redhat.com/en/documentation/red_hat_openshift_data_foundation/4.18/html/managing_and_allocating_storage_resources/enabling-and-disabling-encryption-in-transit-post-deployment_rhodf)
- [ODF NFS storage](https://docs.redhat.com/en/documentation/red_hat_openshift_data_foundation/4.19/html/managing_and_allocating_storage_resources/creating-exports-using-nfs_rhodf)
- [Ceph msgr2 protocol](https://docs.ceph.com/en/latest/dev/msgr2/)
- [ODF in-transit encryption guide](https://hackmd.io/@Yh4a4hAATcW2BNYBJVSx4w/BkukxFUsj)
