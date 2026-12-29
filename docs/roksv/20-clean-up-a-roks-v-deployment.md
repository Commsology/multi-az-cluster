# Delete a ROKS-V deployment and its IBM Cloud resources

Delete the VMs, operators, ODF, cluster, VPC and service instances of a ROKS-V deployment in dependency order, or run terraform destroy.

By the end of this tutorial you will have:

- no VMs, VM networks, NMState, MTV or OpenShift Virtualization left in the cluster;
- the cluster deleted, with ODF disabled first;
- the subnet, public gateway, address prefix and VPC deleted;
- the Object Storage, Monitoring, Logs, Secrets Manager and Key Protect instances deleted, and the Key Protect authorization removed.

This chapter removes resources.

Deleting is permanent. `oc delete vm --all -A` deletes every VM in every namespace, and deleting the cluster removes the ODF data on its NVMe drives. Copy out anything you need first.

![Deletion runs in nine steps. Inside the cluster: the VMs, VLAN network and NMState, then MTV, OpenShift Virtualization and the ODF add-on. In the IBM Cloud account: the cluster, the VPC resources, the service instances, the Key Protect root key and instance, and the authorization policy.](images/20-clean-up-a-roks-v-deployment.drawio.svg)

[Download the editable diagram](images/20-clean-up-a-roks-v-deployment.drawio.svg) to open and edit it in draw.io. Bold labels are deleted in this tutorial, in the order shown.

1. The VMs, the VLAN network and NMState (step 1).
2. MTV (step 2).
3. OpenShift Virtualization (step 3).
4. The ODF add-on (step 4).
5. The cluster (step 5).
6. The subnet, public gateway, address prefix and VPC (step 6).
7. The Object Storage, Monitoring, Logs and Secrets Manager instances (step 7).
8. The Key Protect root key and instance (step 8).
9. The authorization policy (step 9).

## Before you begin

- `source ocp-virt.env` has run in this shell, with the IDs from [chapter 11](11-create-the-roks-v-vpc.md), and you are logged in to IBM Cloud and the cluster.
- If you deployed with Terraform, go straight to the section "Destroy a Terraform deployment".

## Terms used in this tutorial

- **Dependency order:** a resource cannot be deleted while another resource uses it. The steps delete the users first.
- **`--ignore-not-found`:** a flag that makes `oc delete` succeed when the resource is already gone.
- **Authorization policy:** the IAM rule from chapter 11 that lets the Kubernetes service read Key Protect.

## Step 1: Remove the VMs, the VLAN network and NMState

Delete the VMs first. This also releases any attachments to the localnet network. Then remove the network, the policies, the NMState resource, its subscription and its namespace.

```bash
oc delete vm --all -A

oc delete clusteruserdefinednetwork $VNI_UDN_NAME --ignore-not-found
oc delete nncp vpc-vlans br-eth1 --ignore-not-found
oc delete nmstate nmstate --ignore-not-found
oc delete subscription kubernetes-nmstate-operator -n openshift-nmstate --ignore-not-found
oc delete namespace openshift-nmstate --ignore-not-found
```

The VMs, the network `vlan250`, the policies and the `openshift-nmstate` namespace are gone.

## Step 2: Remove MTV

```bash
oc delete forkliftcontroller forklift-controller -n openshift-mtv
oc delete subscription mtv-operator -n openshift-mtv
oc delete namespace openshift-mtv
```

The `openshift-mtv` namespace is gone.

## Step 3: Remove OpenShift Virtualization

```bash
oc delete hyperconverged kubevirt-hyperconverged -n openshift-cnv
oc delete subscription hco-operatorhub -n openshift-cnv
oc delete namespace openshift-cnv
```

The `openshift-cnv` namespace is gone.

## Step 4: Disable ODF

```bash
ibmcloud oc cluster addon disable openshift-data-foundation -c $CLUSTER_NAME
```

The command removes the ODF add-on from the cluster.

## Step 5: Delete the cluster

`-f` skips the confirmation. Deletion takes time, so the commands wait 300 seconds before the next step.

```bash
ibmcloud oc cluster rm --cluster $CLUSTER_NAME -f
echo "Waiting for cluster deletion to complete..."
sleep 300
```

Check with `ibmcloud oc clusters` that the cluster is gone before you go on.

## Step 6: Delete the VPC resources

Delete in dependency order. Detach the public gateway from the subnet first (an empty `--pgw ""`), then delete the gateway, the subnet, the address prefix and the VPC.

```bash
ibmcloud is subnet-update $SUBNET_ID --pgw ""
ibmcloud is public-gateway-delete $PGW_ID -f
ibmcloud is subnet-delete $SUBNET_ID -f

ADDR_PREFIX_ID=$(ibmcloud is vpc-address-prefixes $VPC_ID --output json | jq -r ".[] | select(.name==\"$ADDR_PREFIX_NAME\") | .id")
ibmcloud is vpc-address-prefix-delete $VPC_ID $ADDR_PREFIX_ID -f

ibmcloud is vpc-delete $VPC_ID -f
```

The gateway, subnet, address prefix and VPC are deleted.

## Step 7: Delete the Object Storage, Monitoring, Logs and Secrets Manager instances

```bash
echo "Deleting service instances..."
ibmcloud resource service-instance-delete $COS_NAME -f
ibmcloud resource service-instance-delete $MONITORING_NAME -f
ibmcloud resource service-instance-delete $LOGGING_NAME -f
ibmcloud resource service-instance-delete $SM_NAME -f
```

The four instances are deleted.

## Step 8: Delete the Key Protect root key and instance

Key Protect must have no keys before you delete the instance, so delete the root key first.

```bash
ibmcloud kp key delete $KP_ROOT_KEY_ID --instance-id $KP_INSTANCE_ID -f
ibmcloud resource service-instance-delete $KP_NAME -f
```

The root key and the instance are deleted.

## Step 9: Delete the authorization policy

The command finds the policy from `containers-kubernetes` to `kms` and deletes it if one exists.

**Warning:** the command below selects every authorization policy from `containers-kubernetes` to `kms` in the account, including policies that other clusters use. Before you run it, list the policies with `ibmcloud iam authorization-policies` and delete only the one whose target is the Key Protect instance of this deployment.

```bash
AUTH_POLICY_ID=$(ibmcloud iam authorization-policies --output json | jq -r ".[] | select(.source_service_name==\"containers-kubernetes\" and .target_service_name==\"kms\") | .id")
if [ -n "$AUTH_POLICY_ID" ]; then
  ibmcloud iam authorization-policy-delete $AUTH_POLICY_ID -f
fi

echo "Cleanup complete!"
```

The last line prints `Cleanup complete!`.

## Destroy a Terraform deployment

If Terraform created the deployment, run the destroy command from the directory that holds your Terraform files.

```bash
terraform destroy -var-file="terraform.tfvars"
```

## Next steps

To deploy again, start at [Prepare the environment file for a ROKS-V cluster](10-prepare-the-roks-v-environment.md).

## Where these come from

- [IBM Cloud Kubernetes Service CLI reference](https://cloud.ibm.com/docs/containers?topic=containers-kubernetes-service-cli)
- [IBM Cloud: deploying ODF on VPC clusters](https://cloud.ibm.com/docs/openshift?topic=openshift-deploy-odf-vpc)
- [IBM Cloud Key Protect](https://cloud.ibm.com/docs/key-protect)
