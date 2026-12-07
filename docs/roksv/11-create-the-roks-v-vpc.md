# Create the VPC and supporting services for ROKS-V

Create the VPC, subnet and public gateway, and the Object Storage, Key Protect, Secrets Manager, Logs and Monitoring instances that a ROKS-V cluster uses.

By the end of this tutorial you will have:

- a VPC named `ocp-virt-vpc` with its default security group, network ACL and routing table renamed;
- an address prefix and the subnet `ocp-virt-subnet` (`10.240.0.0/24`) in zone `eu-de-2`, with the public gateway `ocp-virt-pgw` attached;
- instances of Object Storage, Key Protect (with a root key), Secrets Manager (with a secret group), IBM Cloud Logs and IBM Cloud Monitoring;
- an authorization that lets OpenShift read the Key Protect instance;
- every ID saved in `ocp-virt.env`.

![The VPC ocp-virt-vpc in region eu-de holds zone eu-de-2 with the subnet ocp-virt-subnet and the public gateway ocp-virt-pgw. Object Storage, Key Protect, Secrets Manager, Logs and Monitoring sit outside the VPC and are created with it.](images/11-create-the-roks-v-vpc.drawio.svg)

[Download the editable diagram](images/11-create-the-roks-v-vpc.drawio.svg) to open and edit it in draw.io. Every label is bold because this chapter creates all of it. The numbers match the key.

1. The VPC with its renamed defaults (steps 1 and 2).
2. The address prefix and subnet in zone `eu-de-2` (step 3).
3. The public gateway attached to the subnet (step 4).
4. Object Storage for the OpenShift registry (step 5).
5. Key Protect and its root key (step 6).
6. Secrets Manager and its secret group (step 7).
7. IBM Cloud Logs and IBM Cloud Monitoring (step 8).
8. The authorization from OpenShift to Key Protect (step 9).

## Before you begin

- [Prepare the environment file for a ROKS-V cluster](10-prepare-the-roks-v-environment.md) is done. `ocp-virt.env` exists, the CLI is logged in, and `update_env` is defined in this shell.
- Run `source ocp-virt.env` in this shell first. Every command here reads its names from that file.

## Terms used in this tutorial

- **VPC:** a Virtual Private Cloud, your isolated network in IBM Cloud.
- **Address prefix:** the range of addresses that a zone of the VPC may use. A subnet with a custom CIDR must fit inside one.
- **CIDR:** a way to write an address range, such as `10.240.0.0/24`.
- **Public gateway:** a gateway that lets the servers in one subnet start connections to the internet.
- **Security group, network ACL, routing table:** the VPC's rules for traffic to a server, traffic across a subnet, and the paths of traffic. Every VPC is created with one of each.
- **COS:** IBM Cloud Object Storage. A ROKS cluster uses it to store the OpenShift registry.
- **Key Protect:** the IBM Cloud service that holds encryption keys. A root key wraps the keys that encrypt cluster data.
- **CRN:** a cloud resource name, the unique identifier of an IBM Cloud resource.
- **Secrets Manager:** the IBM Cloud service that stores secrets. The cluster gets a secret group in it.
- **Authorization policy:** an IAM rule that lets one service use another. This one lets the Kubernetes service (`containers-kubernetes`) read Key Protect (`kms`).

## Step 1: Create the VPC

Create the VPC and save its ID. The `jq` command picks the ID of the VPC with your VPC name out of the CLI's JSON list, and `update_env` stores it in the file.

```bash
ibmcloud is vpc-create $VPC_NAME

VPC_ID=$(ibmcloud is vpcs --output json | jq -r ".[] | select(.name==\"$VPC_NAME\") | .id")
update_env "VPC_ID" "$VPC_ID"
```

The VPC now exists. `echo $VPC_ID` prints its ID.

## Step 2: Rename the default security group, network ACL and routing table

The VPC came with one security group, one network ACL and one routing table. Rename each to use the name prefix, and save the IDs.

```bash
DEFAULT_SG_ID=$(ibmcloud is vpc $VPC_ID --output json | jq -r '.default_security_group.id')
ibmcloud is security-group-update $DEFAULT_SG_ID --name $SG_NAME
SG_ID=$DEFAULT_SG_ID
update_env "SG_ID" "$SG_ID"

DEFAULT_ACL_ID=$(ibmcloud is vpc $VPC_ID --output json | jq -r '.default_network_acl.id')
ibmcloud is network-acl-update $DEFAULT_ACL_ID --name $ACL_NAME
ACL_ID=$DEFAULT_ACL_ID
update_env "ACL_ID" "$ACL_ID"

DEFAULT_RT_ID=$(ibmcloud is vpc $VPC_ID --output json | jq -r '.default_routing_table.id')
ibmcloud is vpc-routing-table-update $VPC_ID $DEFAULT_RT_ID --name $RT_NAME
RT_ID=$DEFAULT_RT_ID
update_env "RT_ID" "$RT_ID"
```

The three resources are now named `ocp-virt-sg`, `ocp-virt-acl` and `ocp-virt-rt`.

## Step 3: Create the address prefix and the subnet

A subnet with your own CIDR needs an address prefix first. Create the prefix in the zone, then the subnet inside it, attached to the renamed ACL and routing table.

```bash
ibmcloud is vpc-address-prefix-create $ADDR_PREFIX_NAME $VPC_ID $ZONE $SUBNET_CIDR

ibmcloud is subnet-create $SUBNET_NAME $VPC_ID \
  --zone $ZONE \
  --ipv4-cidr-block $SUBNET_CIDR \
  --acl $ACL_ID \
  --rt $RT_ID

SUBNET_ID=$(ibmcloud is subnets --output json | jq -r ".[] | select(.name==\"$SUBNET_NAME\") | .id")
update_env "SUBNET_ID" "$SUBNET_ID"
```

The subnet `ocp-virt-subnet` has the range `10.240.0.0/24`, which is 256 addresses.

## Step 4: Create the public gateway and attach it to the subnet

Create the gateway in the zone, save its ID and attach it to the subnet with `--pgw`. Servers in the subnet can then reach the internet.

```bash
ibmcloud is public-gateway-create $PGW_NAME $VPC_ID $ZONE

PGW_ID=$(ibmcloud is public-gateways --output json | jq -r ".[] | select(.name==\"$PGW_NAME\") | .id")
update_env "PGW_ID" "$PGW_ID"

ibmcloud is subnet-update $SUBNET_ID --pgw $PGW_ID
```

The subnet now has the gateway `ocp-virt-pgw`.

## Step 5: Create the Object Storage instance

The OpenShift registry needs an Object Storage instance. `standard` is the plan, `global` is the location, and `-d premium-global-deployment` selects the deployment.

```bash
ibmcloud resource service-instance-create $COS_NAME cloud-object-storage standard global \
  -d premium-global-deployment

COS_CRN=$(ibmcloud resource service-instance $COS_NAME --output json | jq -r '.[0].crn')
update_env "COS_CRN" "$COS_CRN"
```

The instance `ocp-virt-cos` exists, and its CRN is in the file.

## Step 6: Create the Key Protect instance and its root key

Cluster encryption uses a Key Protect root key. Create the instance on the `tiered-pricing` plan in your region, create the root key in it, and save the CRN, the instance ID (the `guid`) and the key ID.

```bash
ibmcloud resource service-instance-create $KP_NAME kms tiered-pricing $REGION

KP_CRN=$(ibmcloud resource service-instance $KP_NAME --output json | jq -r '.[0].crn')
KP_INSTANCE_ID=$(ibmcloud resource service-instance $KP_NAME --output json | jq -r '.[0].guid')
update_env "KP_CRN" "$KP_CRN"
update_env "KP_INSTANCE_ID" "$KP_INSTANCE_ID"

ibmcloud kp key create $KP_ROOT_KEY_NAME --instance-id $KP_INSTANCE_ID

KP_ROOT_KEY_ID=$(ibmcloud kp keys --instance-id $KP_INSTANCE_ID --output json | jq -r ".[] | select(.name==\"$KP_ROOT_KEY_NAME\") | .id")
update_env "KP_ROOT_KEY_ID" "$KP_ROOT_KEY_ID"
```

The instance `ocp-virt-kp` holds the root key `ocp-virt-root-key`.

## Step 7: Create the Secrets Manager instance and a secret group

Secrets Manager takes 5 to 10 minutes to provision. The loop checks the instance state every 30 seconds and stops when it is `active`. Then the commands save the CRN and ID, create the secret group and save its ID.

```bash
ibmcloud resource service-instance-create $SM_NAME secrets-manager standard $REGION

echo "Waiting for Secrets Manager to provision..."
SM_STATE="provisioning"
while [ "$SM_STATE" != "active" ]; do
  sleep 30
  SM_STATE=$(ibmcloud resource service-instance $SM_NAME --output json | jq -r '.[0].state')
  echo "Current state: $SM_STATE"
done

SM_CRN=$(ibmcloud resource service-instance $SM_NAME --output json | jq -r '.[0].crn')
SM_INSTANCE_ID=$(ibmcloud resource service-instance $SM_NAME --output json | jq -r '.[0].guid')
update_env "SM_CRN" "$SM_CRN"
update_env "SM_INSTANCE_ID" "$SM_INSTANCE_ID"

ibmcloud secrets-manager secret-group-create \
  --instance-id $SM_INSTANCE_ID \
  --name $SM_SECRET_GROUP \
  --description "Secret group for OpenShift Virtualization cluster"

SM_SECRET_GROUP_ID=$(ibmcloud secrets-manager secret-groups --instance-id $SM_INSTANCE_ID --output json | jq -r ".secret_groups[] | select(.name==\"$SM_SECRET_GROUP\") | .id")
update_env "SM_SECRET_GROUP_ID" "$SM_SECRET_GROUP_ID"
```

The loop prints `Current state:` every 30 seconds and ends with `Current state: active`.

## Step 8: Create the Logs and Monitoring instances

The cluster sends logs to IBM Cloud Logs and metrics to IBM Cloud Monitoring. Create one instance of each in your region and save their IDs. The Monitoring service name is `sysdig-monitor`.

```bash
ibmcloud resource service-instance-create $LOGGING_NAME logs standard $REGION

LOGGING_INSTANCE_ID=$(ibmcloud resource service-instance $LOGGING_NAME --output json | jq -r '.[0].guid')
update_env "LOGGING_INSTANCE_ID" "$LOGGING_INSTANCE_ID"

ibmcloud resource service-instance-create $MONITORING_NAME sysdig-monitor graduated-tier $REGION

MONITORING_INSTANCE_ID=$(ibmcloud resource service-instance $MONITORING_NAME --output json | jq -r '.[0].guid')
update_env "MONITORING_INSTANCE_ID" "$MONITORING_INSTANCE_ID"
```

The instances `ocp-virt-logging` and `ocp-virt-monitoring` exist.

## Step 9: Authorize OpenShift to use Key Protect and check the result

The authorization policy lets the Kubernetes service read the Key Protect instance. It allows any OpenShift cluster in the account to use this instance. Then load the file again and print a summary of everything created.

```bash
ibmcloud iam authorization-policy-create containers-kubernetes kms Reader \
  --target-service-instance-id $KP_INSTANCE_ID

source ocp-virt.env

echo "=============================================="
echo "Infrastructure Resources Created:"
echo "=============================================="
echo "VPC:            $VPC_NAME ($VPC_ID)"
echo "Security Group: $SG_NAME ($SG_ID)"
echo "Network ACL:    $ACL_NAME ($ACL_ID)"
echo "Routing Table:  $RT_NAME ($RT_ID)"
echo "Address Prefix: $ADDR_PREFIX_NAME - $SUBNET_CIDR"
echo "Subnet:         $SUBNET_NAME ($SUBNET_ID)"
echo "Public Gateway: $PGW_NAME ($PGW_ID)"
echo "----------------------------------------------"
echo "COS:            $COS_NAME"
echo "Key Protect:    $KP_NAME ($KP_INSTANCE_ID)"
echo "Root Key:       $KP_ROOT_KEY_NAME ($KP_ROOT_KEY_ID)"
echo "Secrets Mgr:    $SM_NAME ($SM_INSTANCE_ID)"
echo "Logging:        $LOGGING_NAME ($LOGGING_INSTANCE_ID)"
echo "Monitoring:     $MONITORING_NAME ($MONITORING_INSTANCE_ID)"
echo "=============================================="
```

The summary lists each resource with its ID. Check that no ID is empty.

## Next steps

Go on to [Create a ROKS-V cluster](12-create-a-roks-v-cluster.md). To delete these resources later, use [Delete a ROKS-V deployment and its IBM Cloud resources](20-clean-up-a-roks-v-deployment.md).

## Where these come from

- [About IBM Cloud VPC](https://cloud.ibm.com/docs/vpc?topic=vpc-about-vpc)
- [IBM Cloud Key Protect](https://cloud.ibm.com/docs/key-protect)
- [IBM Cloud Secrets Manager](https://cloud.ibm.com/docs/secrets-manager)
- [IBM Cloud Object Storage](https://cloud.ibm.com/docs/cloud-object-storage)
- [IBM Cloud cluster encryption](https://cloud.ibm.com/docs/openshift?topic=openshift-encryption)
