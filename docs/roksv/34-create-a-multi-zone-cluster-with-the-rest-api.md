# Create a three-zone ROKS-V cluster with the REST API

Create a ROKS cluster with one bare metal worker in each of three zones in one REST API call, then connect oc and register Secrets Manager.

By the end of this tutorial you will have:

- the cluster `ocp-virt-mz-cluster` on OpenShift `4.20_openshift` with OVN-Kubernetes, in the state `normal`;
- one `bx2d.metal.96x384` worker in each of `us-south-1`, `us-south-2` and `us-south-3`;
- `oc` signed in to the cluster as administrator;
- Secrets Manager registered as the default ingress instance;
- the `vpc-block-csi-driver` add-on disabled.

![The cluster ocp-virt-mz-cluster in the VPC ocp-virt-mz-vpc. The worker pool default has one bare metal worker in each zone, attached to the subnet of that zone. The cluster uses Cloud Object Storage for its registry and Key Protect for worker disk encryption, and registers Secrets Manager for ingress.](images/34-create-a-multi-zone-cluster-with-the-rest-api.drawio.svg)

[Download the editable diagram](images/34-create-a-multi-zone-cluster-with-the-rest-api.drawio.svg) to open it in draw.io. Bold labels with a number are created in this chapter. Grey labels were built in chapters 32 and 33.

1. The cluster `ocp-virt-mz-cluster` (steps 2 and 3).
2. The three bare metal workers of the worker pool `default`, one per zone (steps 2 and 3).
3. The Secrets Manager registration with the cluster (step 5).

## Before you begin

- You finished [Create IBM Cloud services for a multi-zone ROKS-V cluster](33-create-the-supporting-services.md). `SUBNET_IDS`, `VPC_ID`, `COS_CRN`, `KP_INSTANCE_ID`, `KP_ROOT_KEY_ID` and `SM_CRN` hold values.
- Bare metal capacity is available for the flavor in all three zones. `ibmcloud is bare-metal-server-profiles` lists the zones with a free server in its `Available capacity in zones` column. It names the flavor `bx2d.metal.96x384` as `bx2d-metal-96x384`.
- Provisioning takes 2 to 3 hours.

## Terms used in this tutorial

- **REST API:** the IBM Cloud Containers API at `https://containers.cloud.ibm.com`. The endpoint `POST /v2/vpc/createCluster` takes a `zones` array.
- **Worker pool:** a group of workers with the same flavor. The pool `default` spans all three zones.
- **IAM token:** the bearer token that authorises an API call. `ibmcloud iam oauth-tokens` prints it.
- **Pod subnet and service subnet:** the CIDRs for pod addresses and for cluster service addresses.
- **Outbound traffic protection:** a cluster setting that blocks outbound traffic from the cluster. It is disabled here so that the cluster can pull images and updates.
- **Ingress instance:** the Secrets Manager instance that holds the certificates for the cluster's ingress. `--is-default` makes it the default one.
- **VPC block CSI driver:** the add-on that provides VPC block storage to pods. ODF with local NVMe replaces it, so it is not needed.
- **`ERCGSG`:** the error that `ibmcloud oc ingress instance register` returns when Secrets Manager is not fully ready.

## Why the REST API creates a multi-zone cluster

`ibmcloud oc cluster create` takes one `--zone` flag. Table 1 compares the two ways.

| Method | Zones at creation | How |
|---|---|---|
| CLI (`ibmcloud oc cluster create`) | 1 zone | Add zones afterward with `ibmcloud oc zone add`. |
| REST API (`POST /v2/vpc/createCluster`) | All zones at once | Pass a `zones` array in the worker pool. |

The REST API provisions all zones at the same time, so the total time is shorter. The cluster has the minimum of 2 workers at once, because 1 worker in each of 3 zones gives 3 workers. No separate zone-add step is needed.

## Step 1: Build the request inputs

Build the `zones` array from `ZONES` and `SUBNET_IDS`, then read an IAM token and the ID of the resource group. The token goes in the `Authorization` header and the resource group ID in `X-Auth-Resource-Group`.

```bash
ZONES_JSON="["
for i in "${!ZONES[@]}"; do
  zone="${ZONES[$i]}"
  [[ $i -gt 0 ]] && ZONES_JSON+=","
  ZONES_JSON+="{\"id\":\"${zone}\",\"subnetID\":\"${SUBNET_IDS[$zone]}\"}"
done
ZONES_JSON+="]"

IAM_TOKEN=$(ibmcloud iam oauth-tokens --output json | jq -r '.iam_token')
RESOURCE_GROUP_ID=$(ibmcloud resource group "$RESOURCE_GROUP" --output json | jq -r '.[0].id // .id')
```

Run `echo "$ZONES_JSON"` and check that the array has three objects, each with an `id` (a zone) and a `subnetID`.

## Step 2: Create the cluster

Send the request. If the response has a `code` field, the call failed, and the script prints the response and stops. Otherwise it prints the cluster ID.

```bash
log "Creating cluster: ${CLUSTER_NAME} via REST API (${#ZONES[@]} zones, ${WORKERS_PER_ZONE} worker/zone)"

API_RESPONSE=$(curl -s -X POST "https://containers.cloud.ibm.com/global/v2/vpc/createCluster" \
  -H "Authorization: ${IAM_TOKEN}" \
  -H "X-Auth-Resource-Group: ${RESOURCE_GROUP_ID}" \
  -H "Content-Type: application/json" \
  -d @- << EOF
{
  "name": "${CLUSTER_NAME}",
  "kubeVersion": "${OCP_VERSION}",
  "provider": "vpc-gen2",
  "podSubnet": "172.30.0.0/16",
  "serviceSubnet": "172.21.0.0/16",
  "cosInstanceCRN": "${COS_CRN}",
  "networkPlugin": "${CNI}",
  "disablePublicServiceEndpoint": false,
  "disableOutboundTrafficProtection": true,
  "workerPool": {
    "name": "default",
    "flavor": "${BM_FLAVOR}",
    "vpcID": "${VPC_ID}",
    "workerCount": ${WORKERS_PER_ZONE},
    "operatingSystem": "RHCOS",
    "workerVolumeEncryption": {
      "kmsInstanceID": "${KP_INSTANCE_ID}",
      "workerVolumeCRKID": "${KP_ROOT_KEY_ID}"
    },
    "zones": ${ZONES_JSON}
  }
}
EOF
)

if echo "$API_RESPONSE" | jq -e '.code' &>/dev/null; then
  log "ERROR: Cluster creation failed:"
  echo "$API_RESPONSE" | jq .
  exit 1
fi

CLUSTER_ID=$(echo "$API_RESPONSE" | jq -r '.clusterID // .id // empty')
log "Cluster create accepted: ${CLUSTER_ID:-see response}"
echo "$API_RESPONSE" | jq .
```

Table 2 explains each field of the request body.

| Field | Value | Description |
|---|---|---|
| `name` | `ocp-virt-mz-cluster` | The cluster name. |
| `kubeVersion` | `4.20_openshift` | The OpenShift version. |
| `provider` | `vpc-gen2` | VPC Gen 2 infrastructure. |
| `podSubnet` | `172.30.0.0/16` | The pod network CIDR. |
| `serviceSubnet` | `172.21.0.0/16` | The service network CIDR. |
| `cosInstanceCRN` | the COS CRN | The COS instance for the internal registry. |
| `networkPlugin` | `OVNKubernetes` | The CNI that OpenShift Virtualization needs. |
| `disablePublicServiceEndpoint` | `false` | Enables public API access. |
| `disableOutboundTrafficProtection` | `true` | Allows outbound traffic, for image pulls. |
| `workerPool.flavor` | `bx2d.metal.96x384` | Bare metal with NVMe. |
| `workerPool.workerCount` | `1` | Workers per zone. |
| `workerPool.operatingSystem` | `RHCOS` | Red Hat CoreOS. |
| `workerPool.workerVolumeEncryption` | the Key Protect instance and root key | Encrypts the worker disks. |
| `workerPool.zones` | an array of 3 zones with subnet IDs | Creates workers in all zones at once. |

## Step 3: Wait for the cluster

Bare metal provisioning takes 2 to 3 hours. `wait_for_state` checks every 60 seconds, up to 240 times, until the state is `normal`.

```bash
wait_for_state "Cluster ${CLUSTER_NAME}" \
  "ibmcloud oc cluster get --cluster ${CLUSTER_NAME} --output json | jq -r '.state'" \
  "normal" 60 240

log "Cluster ${CLUSTER_NAME} is ready"
```

To watch the progress yourself, run `watch -n 60 "ibmcloud oc cluster get --cluster $CLUSTER_NAME"` and `watch -n 60 "ibmcloud oc workers --cluster $CLUSTER_NAME"`.

## Step 4: Connect oc to the cluster

Write the cluster's administrator kubeconfig, then list the nodes and the cluster version.

```bash
log "Configuring oc/kubectl access"
ibmcloud oc cluster config --cluster "$CLUSTER_NAME" --admin

oc get nodes
oc get clusterversion
```

The node list shows three bare metal nodes, one per zone, all `Ready`:

```text
NAME                              STATUS   ROLES    AGE   VERSION
kube-...-default-000001a2         Ready    worker   30m   v1.33.x
kube-...-default-000002b4         Ready    worker   28m   v1.33.x
kube-...-default-000003c6         Ready    worker   26m   v1.33.x
```

The `VERSION` column shows the Kubernetes version that OpenShift 4.20 is built on, 1.33. The names, ages and patch level on your cluster differ.

## Step 5: Register Secrets Manager with the cluster

Register the Secrets Manager instance as the default ingress instance. The call can fail with `ERCGSG` while Secrets Manager is still becoming ready, so the loop retries up to five times, 30 seconds apart.

```bash
log "Registering Secrets Manager with cluster"
for attempt in 1 2 3 4 5; do
  if ibmcloud oc ingress instance register \
    --cluster "$CLUSTER_NAME" \
    --crn "$SM_CRN" \
    --is-default; then
    log "Secrets Manager registered successfully"
    break
  fi
  if [[ $attempt -eq 5 ]]; then
    log "ERROR: Secrets Manager registration failed after ${attempt} attempts"
    exit 1
  fi
  log "SM registration attempt ${attempt} failed, retrying in 30s..."
  sleep 30
done
```

The loop prints `Secrets Manager registered successfully`.

## Step 6: Disable the VPC block CSI driver

ODF with local NVMe provides the storage, so the VPC block CSI driver is not needed. Disable the add-on.

```bash
log "Disabling VPC Block CSI Driver addon"
ibmcloud oc cluster addon disable vpc-block-csi-driver -c "$CLUSTER_NAME" -f

log "Post-cluster setup complete"
```

## Step 7: Check that the workers are in three zones

List the nodes with their zone label. Each of the three zones has one worker. The same check is in [Check the zone layout of an OpenShift Virtualization cluster](../common/verify-the-zone-layout.md).

```bash
oc get nodes -L topology.kubernetes.io/zone
```

Check that the `ZONE` column lists `us-south-1`, `us-south-2` and `us-south-3`, one node each.

## Next steps

[Enable ODF with zone failure domains](35-enable-odf-with-zone-failure-domains.md) adds the storage. To delete the cluster, see [Clean up a multi-zone ROKS-V deployment](40-clean-up-a-multi-zone-roks-v-deployment.md).

## Where these come from

- [IBM Cloud Containers API](https://containers.cloud.ibm.com/global/swagger-global-api/)
- [IBM Cloud OpenShift version information](https://cloud.ibm.com/docs/openshift?topic=openshift-openshift_versions)
- [IBM Cloud cluster encryption](https://cloud.ibm.com/docs/openshift?topic=openshift-encryption)
