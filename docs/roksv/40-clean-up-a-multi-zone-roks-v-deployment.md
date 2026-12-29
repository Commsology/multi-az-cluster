# Clean up a multi-zone ROKS-V deployment on IBM Cloud

Delete the VMs, operators, ODF, cluster, VPC and services of a multi-zone ROKS-V deployment in the order that their dependencies need.

By the end of this tutorial you will have removed:

- the VMs, the MTV and OpenShift Virtualization operators and the ODF add-on;
- the Transit Gateway connection and the cluster;
- the per-zone subnets, public gateways and address prefixes, then the VPC;
- the Cloud Object Storage, monitoring, logging and Secrets Manager instances;
- the Key Protect root key and instance, and the IAM authorization.

The cleanup deletes data. Deleting the cluster destroys every VM disk.

![Nine deletions in order: the VMs, MTV and OpenShift Virtualization, the ODF add-on, the Transit Gateway connection, the cluster, the per-zone VPC resources, the VPC, the service instances, then Key Protect and the IAM authorization.](images/40-clean-up-a-multi-zone-roks-v-deployment.drawio.svg)

[Download the editable diagram](images/40-clean-up-a-multi-zone-roks-v-deployment.drawio.svg) to open it in draw.io. The numbers give the order of deletion. Nothing in the diagram is created.

1. Delete the VMs (step 1).
2. Remove MTV and OpenShift Virtualization (step 2).
3. Disable ODF (step 3).
4. Remove the Transit Gateway connection (step 4).
5. Delete the cluster (step 5).
6. Delete subnets, public gateways and address prefixes (step 6).
7. Delete the VPC (step 7).
8. Delete the service instances (step 8).
9. Delete Key Protect and the IAM authorization (step 9).

## Before you begin

- The variable block from [chapter 31](31-prepare-the-tools-and-variables-for-a-multi-zone-cluster.md) is loaded, with `ZONES`, `NAME_PREFIX`, `VPC_ID`, `KP_ROOT_KEY_ID`, `KP_INSTANCE_ID`, `TGW_ID` and the service names. If you start a new shell, set `VPC_ID` again.
- `TGW_CONN_NAME` is `ocp-virt-mz-tgw-conn`, the connection from [chapter 37](37-connect-to-transit-gateway-and-set-the-default-storage-class.md).
- `oc` is signed in and the commands in this chapter run in that session.

## Terms used in this tutorial

- **Dependency order:** a resource cannot be deleted while another one uses it. A subnet cannot be deleted while a public gateway is attached, and a VPC cannot be deleted while it holds subnets.
- **Address prefix:** the address range that a VPC reserves in one zone.
- **IAM authorization policy:** the rule that let the cluster service `containers-kubernetes` read Key Protect.

## Step 1: Delete the VMs

Delete every VM in every namespace first, so that their disks are released.

```bash
oc delete vm --all -A
```

## Step 2: Remove MTV and OpenShift Virtualization

Delete the custom resource, the subscription and the namespace of each operator. MTV goes first, then OpenShift Virtualization.

```bash
oc delete forkliftcontroller forklift-controller -n openshift-mtv
oc delete subscription mtv-operator -n openshift-mtv
oc delete namespace openshift-mtv

oc delete hyperconverged kubevirt-hyperconverged -n openshift-cnv
oc delete subscription hco-operatorhub -n openshift-cnv
oc delete namespace openshift-cnv
```

## Step 3: Disable ODF

Disable the ODF add-on.

```bash
ibmcloud oc cluster addon disable openshift-data-foundation -c "$CLUSTER_NAME"
```

## Step 4: Remove the Transit Gateway connection

Delete the connection of the VPC from the gateway. The gateway itself stays.

```bash
ibmcloud tg connection-delete "$TGW_ID" "$TGW_CONN_NAME" -f
```

## Step 5: Delete the cluster

Delete the cluster, then wait 300 seconds. The VPC resources cannot be deleted until the cluster is gone.

```bash
ibmcloud oc cluster rm --cluster "$CLUSTER_NAME" -f
echo "Waiting for cluster deletion to complete..."
sleep 300
```

## Step 6: Delete the per-zone VPC resources

For each zone, the loop detaches the public gateway from the subnet, deletes the gateway, deletes the subnet and deletes the address prefix. The `2>/dev/null || true` parts let the loop go on if a resource is already gone.

```bash
for zone in "${ZONES[@]}"; do
  subnet_name="${NAME_PREFIX}-subnet-${zone}"
  pgw_name="${NAME_PREFIX}-pgw-${zone}"
  prefix_name="${NAME_PREFIX}-prefix-${zone}"

  subnet_id=$(ibmcloud is subnets --output json | jq -r ".[] | select(.name==\"${subnet_name}\") | .id")
  pgw_id=$(ibmcloud is public-gateways --output json | jq -r ".[] | select(.name==\"${pgw_name}\") | .id")

  # Detach public gateway, then delete
  ibmcloud is subnet-update "$subnet_id" --pgw "" 2>/dev/null || true
  ibmcloud is public-gateway-delete "$pgw_id" -f 2>/dev/null || true
  ibmcloud is subnet-delete "$subnet_id" -f 2>/dev/null || true

  # Delete address prefix
  prefix_id=$(ibmcloud is vpc-address-prefixes "$VPC_ID" --output json | jq -r ".[] | select(.name==\"${prefix_name}\") | .id")
  ibmcloud is vpc-address-prefix-delete "$VPC_ID" "$prefix_id" -f 2>/dev/null || true
done
```

## Step 7: Delete the VPC

Delete the VPC now that it holds no subnets.

```bash
ibmcloud is vpc-delete "$VPC_ID" -f
```

## Step 8: Delete the service instances

Delete the Cloud Object Storage, monitoring, logging and Secrets Manager instances.

```bash
ibmcloud resource service-instance-delete "$COS_NAME" -f
ibmcloud resource service-instance-delete "$MONITORING_NAME" -f
ibmcloud resource service-instance-delete "$LOGGING_NAME" -f
ibmcloud resource service-instance-delete "$SM_NAME" -f
```

## Step 9: Delete Key Protect and the IAM authorization

Key Protect refuses to delete an instance that still holds keys, so delete the root key first. Then delete the instance, look up the authorization from `containers-kubernetes` to `kms` and delete it.

**Warning:** the command below selects every authorization policy from `containers-kubernetes` to `kms` in the account, including policies that other clusters use. Before you run it, list the policies with `ibmcloud iam authorization-policies` and delete only the one whose target is the Key Protect instance of this deployment.

```bash
ibmcloud kp key delete "$KP_ROOT_KEY_ID" --instance-id "$KP_INSTANCE_ID" -f
ibmcloud resource service-instance-delete "$KP_NAME" -f

AUTH_POLICY_ID=$(ibmcloud iam authorization-policies --output json | jq -r ".[] | select(.source_service_name==\"containers-kubernetes\" and .target_service_name==\"kms\") | .id")
if [ -n "$AUTH_POLICY_ID" ]; then
  ibmcloud iam authorization-policy-delete "$AUTH_POLICY_ID" -f
fi

echo "Cleanup complete!"
```

The last line prints `Cleanup complete!`.

## Next steps

To build the deployment again, start at [Prepare tools and variables for a multi-zone ROKS-V cluster](31-prepare-the-tools-and-variables-for-a-multi-zone-cluster.md).

## Where these come from

- [IBM Cloud Kubernetes Service CLI reference](https://cloud.ibm.com/docs/containers?topic=containers-kubernetes-service-cli)
- [About IBM Cloud VPC](https://cloud.ibm.com/docs/vpc?topic=vpc-about-vpc)
- [IBM Cloud Transit Gateway](https://cloud.ibm.com/docs/transit-gateway)
