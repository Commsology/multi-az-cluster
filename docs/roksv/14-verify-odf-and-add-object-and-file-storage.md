# Verify ODF features and add file and object storage

Check ODF encryption in transit, NFS and KMS encryption, then create an NFS volume claim and an object bucket claim to test file and object storage.

By the end of this tutorial you will have:

- confirmation that ODF uses encryption in transit, NFS and KMS encryption;
- a bound NFS volume claim named `nfs-pvc-example` on the storage class `ocs-storagecluster-ceph-nfs`;
- an object bucket claim named `my-bucket` on the NooBaa storage class, with its S3 endpoint and credentials read into shell variables;
- the commands that change an ODF feature after deployment.

![In the namespace default, the volume claim nfs-pvc-example uses the storage class ocs-storagecluster-ceph-nfs and the object bucket claim my-bucket uses the storage class openshift-storage.noobaa.io. NooBaa answers the bucket claim with a secret and a config map named my-bucket. All of it runs on ODF in the namespace openshift-storage.](images/14-verify-odf-and-add-object-and-file-storage.drawio.svg)

[Download the editable diagram](images/14-verify-odf-and-add-object-and-file-storage.drawio.svg) to open and edit it in draw.io. Grey labels were built in earlier chapters. Bold labels are created here.

1. The NFS volume claim `nfs-pvc-example` (step 4).
2. The object bucket claim `my-bucket` (step 6).
3. The secret and config map that NooBaa creates for the bucket (step 7).

## Before you begin

- [Enable ODF on local NVMe storage in a ROKS-V cluster](13-enable-odf-on-local-nvme.md) is done and the StorageCluster is ready.
- You are logged in to the cluster with `oc`.
- The Ceph tools pod (label `app=rook-ceph-tools`) is running. Step 1 uses it. [Why is the ODF storage on my ROKS-V cluster not ready?](19-troubleshoot-odf-and-the-operators.md) shows how to enable it.

## Terms used in this tutorial

- **msgr2:** the Ceph wire protocol. Its secure mode encrypts traffic between Ceph components.
- **Ceph tools pod:** a pod with the Ceph command line tools. `ceph config dump` and other commands run inside it.
- **PVC:** a PersistentVolumeClaim, a request for storage from a storage class.
- **ReadWriteMany:** an access mode that lets many pods mount the same volume at once. NFS volumes support it.
- **NooBaa and MCG:** NooBaa is the Multicloud Object Gateway, the S3-compatible object storage in ODF.
- **Object bucket claim (OBC):** a request for a bucket. NooBaa creates the bucket, then a secret with the access keys and a config map with the endpoint.
- **Bucket class:** the policy that decides where NooBaa stores a bucket's data.

## Step 1: Verify encryption in transit

The StorageCluster's `network` section shows the encryption setting. Ceph's message settings (`ms_`) show the secure mode that msgr2 uses.

```bash
oc get storagecluster ocs-storagecluster -n openshift-storage -o yaml | grep -A5 'network:'

TOOLS_POD=$(oc get pods -n openshift-storage -l app=rook-ceph-tools -o name | head -1)
oc -n openshift-storage exec -it $TOOLS_POD -- ceph config dump | grep ms_
```

The Ceph settings show `secure` mode.

## Step 2: Verify that NFS is enabled

The add-on was deployed with `enableNFS=true`. Check the Ceph NFS resource, its pods and the storage class.

```bash
oc get cephnfs -n openshift-storage
oc get pods -n openshift-storage | grep nfs
oc get storageclass ocs-storagecluster-ceph-nfs
```

Each command lists a resource. The storage class `ocs-storagecluster-ceph-nfs` exists.

## Step 3: Verify cluster encryption

Check that the KMS integration is in the StorageCluster definition.

```bash
oc get storagecluster ocs-storagecluster -n openshift-storage -o yaml | grep -A10 encryption
```

The output lists the encryption settings of the StorageCluster.

## Step 4: Create an NFS volume claim

Request a 10 GiB `ReadWriteMany` volume from the NFS storage class. Then check its status.

```bash
cat << 'EOF' | oc apply -f -
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: nfs-pvc-example
  namespace: default
spec:
  accessModes:
    - ReadWriteMany
  resources:
    requests:
      storage: 10Gi
  storageClassName: ocs-storagecluster-ceph-nfs
EOF

oc get pvc nfs-pvc-example
```

The claim `nfs-pvc-example` reaches the status `Bound`.

## Step 5: Verify NooBaa

NooBaa provides S3-compatible object storage. By default, ODF deploys it with a backing store on the default RBD storage class. The commands show the NooBaa resource, its pods, its status, the S3 endpoint and the bucket classes.

```bash
oc get noobaa -n openshift-storage
oc get pods -n openshift-storage | grep noobaa
oc describe noobaa noobaa -n openshift-storage
oc get noobaa noobaa -n openshift-storage -o jsonpath='{.status.services.serviceS3.externalDNS[0]}'
oc get bucketclass -n openshift-storage
```

The `jsonpath` command prints the external DNS name of the S3 service.

## Step 6: Create an object bucket claim

Ask NooBaa for a bucket named from `my-bucket`. `generateBucketName` makes NooBaa add a random suffix. `storageClassName: openshift-storage.noobaa.io` selects the NooBaa storage class.

```bash
cat << 'EOF' | oc apply -f -
apiVersion: objectbucket.io/v1alpha1
kind: ObjectBucketClaim
metadata:
  name: my-bucket
  namespace: default
spec:
  generateBucketName: my-bucket
  storageClassName: openshift-storage.noobaa.io
EOF

oc get obc my-bucket -n default
```

The command lists the claim. Run it again until the claim reports that it is bound.

## Step 7: Read the bucket credentials

NooBaa answers the claim with a secret and a config map, both named `my-bucket`. The secret holds the S3 keys. The config map holds the bucket name and host. The commands print both, then export the keys, the bucket name and the host as variables.

```bash
oc get secret my-bucket -n default -o yaml
oc get configmap my-bucket -n default -o yaml

export AWS_ACCESS_KEY_ID=$(oc get secret my-bucket -n default -o jsonpath='{.data.AWS_ACCESS_KEY_ID}' | base64 -d)
export AWS_SECRET_ACCESS_KEY=$(oc get secret my-bucket -n default -o jsonpath='{.data.AWS_SECRET_ACCESS_KEY}' | base64 -d)
export BUCKET_NAME=$(oc get obc my-bucket -n default -o jsonpath='{.spec.bucketName}')
export BUCKET_HOST=$(oc get obc my-bucket -n default -o jsonpath='{.spec.endpoint.bucketHost}')

echo "Bucket: $BUCKET_NAME"
echo "Host: $BUCKET_HOST"
```

The last two lines print the generated bucket name and its host.

## Step 8: Change a feature after deployment

You can turn on a feature after the first deployment with the add-on update command. The change then shows in the IBM Cloud console. Run the command for the feature you need.

```bash
ibmcloud oc cluster addon update openshift-data-foundation -c $CLUSTER_NAME \
  --param "enableNFS=true"

ibmcloud oc cluster addon update openshift-data-foundation -c $CLUSTER_NAME \
  --param "encryptionInTransit=true"

ibmcloud oc cluster addon update openshift-data-foundation -c $CLUSTER_NAME \
  --param "addSingleReplicaPool=true"
```

The three commands enable NFS, encryption in transit and the single-replica pool. The single-replica pool has no redundancy. On IBM Cloud, single-replica pools do not work with rack-based failure domains, because the Ceph device classes do not match.

## Next steps

Delete the examples with `oc delete pvc nfs-pvc-example -n default` and `oc delete obc my-bucket -n default` when you no longer need them. Go on to [Install NMState and OpenShift Virtualization](15-install-nmstate-and-openshift-virtualization.md).

## Where these come from

- [IBM Cloud: deploying ODF on VPC clusters](https://cloud.ibm.com/docs/openshift?topic=openshift-deploy-odf-vpc)
- [ODF NFS storage](https://docs.redhat.com/en/documentation/red_hat_openshift_data_foundation/4.19/html/managing_and_allocating_storage_resources/creating-exports-using-nfs_rhodf)
- [ODF encryption in transit](https://docs.redhat.com/en/documentation/red_hat_openshift_data_foundation/4.18/html/managing_and_allocating_storage_resources/enabling-and-disabling-encryption-in-transit-post-deployment_rhodf)
- [Red Hat OpenShift Data Foundation documentation](https://docs.redhat.com/en/documentation/red_hat_openshift_data_foundation)
