# Enable ODF on local NVMe storage in a ROKS-V cluster

Create the Key Protect secret for ODF encryption, enable the OpenShift Data Foundation add-on on the workers' local NVMe drives, and check that it is ready.

By the end of this tutorial you will have:

- the namespace `openshift-storage` and the secret `ibm-kp-secret` that holds your Key Protect credentials;
- the ODF add-on `4.20.0` enabled with NFS, object storage, encryption at rest and encryption in transit;
- a ready StorageCluster, and the storage class `ocs-storagecluster-ceph-rbd-virtualization` that VM disks use.

![In the cluster ocp-virt-cluster, the ODF add-on in the namespace openshift-storage uses the NVMe drives of the two workers through the localblock storage class. The secret ibm-kp-secret holds the credentials that let ODF use the Key Protect root key.](images/13-enable-odf-on-local-nvme.drawio.svg)

[Download the editable diagram](images/13-enable-odf-on-local-nvme.drawio.svg) to open and edit it in draw.io. Grey labels were built in earlier chapters. Bold labels are created here.

1. The namespace and the KMS secret (steps 2 to 4).
2. The ODF add-on in `openshift-storage` (steps 5 to 7).
3. The local NVMe drives, shown as `localblock` volumes, that ODF turns into OSDs (step 8).

## Before you begin

- [Create a ROKS-V cluster on bare metal workers](12-create-a-roks-v-cluster.md) is done. `oc get nodes` lists the workers.
- `ocp-virt.env` holds `KP_ROOT_KEY_ID`, `KP_INSTANCE_ID`, `KP_NAME` and the ODF settings from [chapter 10](10-prepare-the-roks-v-environment.md). Run `source ocp-virt.env` in this shell.
- The ODF version matches the OpenShift version: ODF `4.20.0` for OpenShift `4.20`.

## Terms used in this tutorial

- **StorageCluster:** the Kubernetes resource that describes the ODF storage system. It is `ocs-storagecluster` here.
- **Ceph:** the storage system underneath ODF. It stores each object three times by default.
- **localblock:** the storage class for the raw NVMe devices of the workers. ODF builds its OSDs on volumes from this class.
- **KMS secret:** a Kubernetes secret that holds the credentials ODF needs to ask Key Protect for the key.
- **Encryption in transit:** encryption of the traffic between Ceph components (msgr2, the Ceph wire protocol).
- **NFS and NooBaa:** optional ODF features. NFS gives file volumes that many pods share. NooBaa, also called the Multicloud Object Gateway (MCG), gives S3-compatible object storage.
- **Resource profile:** a preset for the CPU and memory that ODF uses.

## Step 1: Make sure you have cluster access

The secret and the add-on settings go to the cluster, so refresh your `oc` configuration first.

```bash
ibmcloud oc cluster config --cluster $CLUSTER_NAME --admin
```

The command saves the cluster's administrator configuration for `oc`.

## Step 2: Create the openshift-storage namespace

ODF runs in `openshift-storage`, and the secret must be there. `--dry-run=client -o yaml` prints the namespace without creating it, and `oc apply` creates it only if it is missing.

```bash
oc create namespace openshift-storage --dry-run=client -o yaml | oc apply -f -
```

The namespace `openshift-storage` exists.

## Step 3: Create the KMS secret

ODF reads two values from the secret: the Service ID API key and the Key Protect root key ID. Secret data must be base64 encoded, so the first two lines encode them.

```bash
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
```

`IBM_KP_SERVICE_API_KEY` is the API key that reaches Key Protect. Use the API key of a Service ID that has Reader access to the Key Protect instance, and set it as `KP_SERVICE_API_KEY`. Do not use your account API key, because the secret can be read inside the cluster. `IBM_KP_CUSTOMER_ROOT_KEY` is the ID of the root key.

## Step 4: Check the secret

```bash
oc get secret ibm-kp-secret -n openshift-storage
```

The output lists `ibm-kp-secret` with type `Opaque` and 2 data items.

## Step 5: Check the ODF versions and options

List the add-on versions, then the options for the version in `ODF_VERSION`.

```bash
ibmcloud oc cluster addon versions --addon openshift-data-foundation
ibmcloud oc cluster addon options --addon openshift-data-foundation --version $ODF_VERSION
```

The first command lists the ODF versions that you can enable. The second lists the parameters that the add-on accepts.

## Step 6: Enable ODF with the NVMe settings

Enable the add-on with all the features. Each `--param` sets one option. The tables explain them.

```bash
ibmcloud oc cluster addon enable openshift-data-foundation \
  -c $CLUSTER_NAME \
  --version $ODF_VERSION \
  --param "odfDeploy=true" \
  --param "osdSize=$OSD_SIZE" \
  --param "numOfOsd=$NUM_OF_OSD" \
  --param "osdStorageClassName=$OSD_STORAGE_CLASS" \
  --param "autoDiscoverDevices=$AUTO_DISCOVER_DEVICES" \
  --param "billingType=$BILLING_TYPE" \
  --param "resourceProfile=$RESOURCE_PROFILE" \
  --param "workerNodes=$WORKER_NODES" \
  --param "enableNFS=$ENABLE_NFS" \
  --param "ignoreNoobaa=$IGNORE_NOOBAA" \
  --param "disableNoobaaLB=$DISABLE_NOOBAA_LB" \
  --param "useCephRBDAsDefaultStorageClass=$USE_CEPH_RBD_DEFAULT" \
  --param "addSingleReplicaPool=$ADD_SINGLE_REPLICA_POOL" \
  --param "clusterEncryption=$CLUSTER_ENCRYPTION" \
  --param "encryptionInTransit=$ENCRYPTION_IN_TRANSIT" \
  --param "hpcsEncryption=$CLUSTER_ENCRYPTION" \
  --param "hpcsSecretName=ibm-kp-secret" \
  --param "hpcsInstanceId=$KP_INSTANCE_ID" \
  --param "hpcsServiceName=$KP_NAME" \
  --param "hpcsBaseUrl=https://$REGION.kms.cloud.ibm.com" \
  --param "hpcsTokenUrl=https://iam.cloud.ibm.com/oidc/token" \
  --param "taintNodes=$TAINT_NODES"
```

These parameters set the storage and the features.

| Parameter | Value | What it sets |
|---|---|---|
| `odfDeploy` | `true` | Deploys ODF. |
| `osdSize` | `2980Gi` | The size of each OSD volume. It must match the real size of the NVMe volumes. |
| `numOfOsd` | `1` | The OSDs per node, from 1 to 8. |
| `osdStorageClassName` | `localblock` | The storage class that supplies the OSD volumes. |
| `autoDiscoverDevices` | `true` | Finds the drives of new nodes automatically. |
| `billingType` | `advanced` | The ODF billing type. |
| `resourceProfile` | `balanced` | `balanced`, `lean` or `performance`. |
| `workerNodes` | `all` | The nodes ODF uses. |
| `enableNFS` | `true` | Creates the NFS storage class. |
| `ignoreNoobaa` | `false` | `false` deploys NooBaa object storage. |
| `disableNoobaaLB` | `false` | `false` enables the external NooBaa load balancer. |
| `useCephRBDAsDefaultStorageClass` | `false` | Whether Ceph RBD becomes the default storage class. |
| `addSingleReplicaPool` | `false` | Adds a pool with no redundancy for scratch data. |
| `taintNodes` | `false` | Reserves the nodes for ODF workloads when `true`. |

These parameters set encryption. Their names begin with `hpcs`, but the values here point to Key Protect.

| Parameter | Value | What it sets |
|---|---|---|
| `clusterEncryption` | `true` | Encrypts the OSD volumes at rest. |
| `encryptionInTransit` | `true` | Encrypts all storage network traffic (msgr2). |
| `hpcsEncryption` | `true` | Turns on key management through the Key Protect settings in this table. |
| `hpcsSecretName` | `ibm-kp-secret` | The secret from step 3. |
| `hpcsInstanceId`, `hpcsServiceName` | `$KP_INSTANCE_ID`, `$KP_NAME` | The Key Protect instance ID and name. |
| `hpcsBaseUrl` | `https://eu-de.kms.cloud.ibm.com` | The Key Protect endpoint in your region. |
| `hpcsTokenUrl` | `https://iam.cloud.ibm.com/oidc/token` | The IBM Cloud IAM token endpoint. |

The command starts the installation.

## Step 7: Watch the installation

ODF takes 15 to 30 minutes to install. The command refreshes the pod list in `openshift-storage` every 30 seconds.

```bash
watch -n 30 "oc get pods -n openshift-storage"
```

Stop it with Ctrl+C when the pods are running.

## Step 8: Check that ODF is ready

Check the StorageCluster, list the ODF storage classes, and confirm that the virtualization storage class exists. VM disks use that class.

```bash
oc get storagecluster -n openshift-storage
oc get storageclass | grep ocs
oc get storageclass ocs-storagecluster-ceph-rbd-virtualization
```

The StorageCluster is listed with its phase. The `ocs` storage classes include `ocs-storagecluster-ceph-rbd-virtualization`. If the StorageCluster stays unready, use [Why is the ODF storage on my ROKS-V cluster not ready?](19-troubleshoot-odf-and-the-operators.md).

## Next steps

Go on to [Verify ODF and add object and file storage](14-verify-odf-and-add-object-and-file-storage.md). For the storage classes, see [Choose an ODF storage class for VMs](../common/choose-an-odf-storage-class-for-vms.md).

## Where these come from

- [IBM Cloud: deploying ODF on VPC clusters](https://cloud.ibm.com/docs/openshift?topic=openshift-deploy-odf-vpc)
- [Red Hat OpenShift Data Foundation documentation](https://docs.redhat.com/en/documentation/red_hat_openshift_data_foundation)
- [IBM Cloud Key Protect](https://cloud.ibm.com/docs/key-protect)
