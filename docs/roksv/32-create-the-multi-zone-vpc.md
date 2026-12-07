# Create a three-zone VPC for a multi-zone ROKS-V cluster

Create a VPC with manual address prefixes, then give each of three zones an address prefix, a subnet and a public gateway for the cluster network.

By the end of this tutorial you will have:

- the VPC `ocp-virt-mz-vpc` with manual address prefix management;
- its default security group, network ACL and routing table renamed `ocp-virt-mz-sg`, `ocp-virt-mz-acl` and `ocp-virt-mz-rt`;
- in each of `us-south-1`, `us-south-2` and `us-south-3`, an address prefix, a subnet and a public gateway attached to the subnet.

![The VPC ocp-virt-mz-vpc in the region us-south with three zones. Each zone holds a subnet (10.20.10.0/24, 10.20.20.0/24 and 10.20.30.0/24) with a public gateway attached.](images/32-create-the-multi-zone-vpc.drawio.svg)

[Download the editable diagram](images/32-create-the-multi-zone-vpc.drawio.svg) to open it in draw.io. Bold labels with a number are created in this chapter. The grey frame is the region.

1. The VPC with manual address prefix management (step 1).
2. The security group, network ACL and routing table, renamed (steps 2 to 4).
3. The address prefix and subnet of each zone (steps 5 and 6).
4. The public gateway of each zone, attached to its subnet (step 7).

## Before you begin

- You finished [Prepare tools and variables for a multi-zone ROKS-V cluster](31-prepare-the-tools-and-variables-for-a-multi-zone-cluster.md). The variable block is loaded and the `ibmcloud` session targets `ocp-virt-mz-rg`.
- Run the commands in that shell session. They fill `VPC_ID`, `VPC_CRN`, `SG_ID`, `ACL_ID`, `RT_ID`, `SUBNET_IDS` and `PGW_IDS`.

## Terms used in this tutorial

- **Address prefix:** a range of addresses that a VPC reserves in one zone. A subnet is carved out of an address prefix.
- **Manual address prefix management:** a VPC setting that stops IBM Cloud from creating a default prefix in every zone. You create the prefixes yourself.
- **Subnet:** a block of addresses in one zone. Worker nodes get their addresses from it.
- **Public gateway:** a gateway that gives the resources of one subnet outbound access to the internet.
- **Network ACL and security group:** the rules that filter traffic at the subnet and at the instance. A new VPC has a default one of each.
- **Routing table:** the table of routes of the VPC. A new VPC has a default one.

## Step 1: Create the VPC

Create the VPC with `--address-prefix-management manual`. By default IBM Cloud creates address prefixes that can overlap with the CIDRs of your existing network. Manual management gives you control of the IP space, which matters when the VPC connects through a Transit Gateway.

```bash
log "Creating VPC: ${VPC_NAME}"
ibmcloud is vpc-create "$VPC_NAME" --address-prefix-management manual

VPC_ID=$(ibmcloud is vpcs --output json | jq -r ".[] | select(.name==\"${VPC_NAME}\") | .id")
VPC_CRN=$(ibmcloud is vpcs --output json | jq -r ".[] | select(.name==\"${VPC_NAME}\") | .crn")
log "VPC created: ${VPC_ID}"
```

The last line prints the ID of the new VPC.

## Step 2: Rename the default security group

Rename the default security group so that its name carries the prefix.

```bash
DEFAULT_SG_ID=$(ibmcloud is vpc "$VPC_ID" --output json | jq -r '.default_security_group.id')
ibmcloud is security-group-update "$DEFAULT_SG_ID" --name "$SG_NAME"
SG_ID=$DEFAULT_SG_ID
log "Security Group renamed: ${SG_NAME} (${SG_ID})"
```

## Step 3: Rename the default network ACL

Rename the default network ACL in the same way. Step 6 attaches it to each subnet.

```bash
DEFAULT_ACL_ID=$(ibmcloud is vpc "$VPC_ID" --output json | jq -r '.default_network_acl.id')
ibmcloud is network-acl-update "$DEFAULT_ACL_ID" --name "$ACL_NAME"
ACL_ID=$DEFAULT_ACL_ID
log "Network ACL renamed: ${ACL_NAME} (${ACL_ID})"
```

## Step 4: Rename the default routing table

Rename the default routing table. Step 6 attaches it to each subnet.

```bash
DEFAULT_RT_ID=$(ibmcloud is vpc "$VPC_ID" --output json | jq -r '.default_routing_table.id')
ibmcloud is vpc-routing-table-update "$VPC_ID" "$DEFAULT_RT_ID" --name "$RT_NAME"
RT_ID=$DEFAULT_RT_ID
log "Routing Table renamed: ${RT_NAME} (${RT_ID})"
```

## Step 5: Create the zone resources in a loop

The loop runs once for each zone in `ZONES`. In each pass it creates the address prefix, the subnet and the public gateway, and attaches the gateway to the subnet. The next two steps explain what each part does, and the loop is a single command block.

```bash
for zone in "${ZONES[@]}"; do
  cidr="${SUBNET_CIDRS[$zone]}"
  prefix_name="${NAME_PREFIX}-prefix-${zone}"
  subnet_name="${NAME_PREFIX}-subnet-${zone}"
  pgw_name="${NAME_PREFIX}-pgw-${zone}"

  log "Zone ${zone}: creating address prefix ${prefix_name} (${cidr})"
  ibmcloud is vpc-address-prefix-create "$prefix_name" "$VPC_ID" "$zone" "$cidr"

  log "Zone ${zone}: creating subnet ${subnet_name}"
  ibmcloud is subnet-create "$subnet_name" "$VPC_ID" \
    --zone "$zone" \
    --ipv4-cidr-block "$cidr" \
    --acl "$ACL_ID" \
    --rt "$RT_ID"

  SUBNET_IDS[$zone]=$(ibmcloud is subnets --output json | jq -r ".[] | select(.name==\"${subnet_name}\") | .id")
  log "Zone ${zone}: subnet created (${SUBNET_IDS[$zone]})"

  log "Zone ${zone}: creating public gateway ${pgw_name}"
  ibmcloud is public-gateway-create "$pgw_name" "$VPC_ID" "$zone"

  PGW_IDS[$zone]=$(ibmcloud is public-gateways --output json | jq -r ".[] | select(.name==\"${pgw_name}\") | .id")
  log "Zone ${zone}: attaching public gateway (${PGW_IDS[$zone]})"
  ibmcloud is subnet-update "${SUBNET_IDS[$zone]}" --pgw "${PGW_IDS[$zone]}"
done

log "VPC infrastructure complete across ${#ZONES[@]} zones"
```

The last line prints `VPC infrastructure complete across 3 zones`.

## Step 6: Check the address prefixes and subnets

The loop creates the address prefix first, so that the subnet CIDR lies inside a prefix of its zone. The subnet takes the renamed network ACL (`--acl`) and routing table (`--rt`). Table 1 lists what the loop created in each zone.

| Zone | Address prefix | Subnet | CIDR | Public gateway |
|---|---|---|---|---|
| `us-south-1` | `ocp-virt-mz-prefix-us-south-1` | `ocp-virt-mz-subnet-us-south-1` | `10.20.10.0/24` | `ocp-virt-mz-pgw-us-south-1` |
| `us-south-2` | `ocp-virt-mz-prefix-us-south-2` | `ocp-virt-mz-subnet-us-south-2` | `10.20.20.0/24` | `ocp-virt-mz-pgw-us-south-2` |
| `us-south-3` | `ocp-virt-mz-prefix-us-south-3` | `ocp-virt-mz-subnet-us-south-3` | `10.20.30.0/24` | `ocp-virt-mz-pgw-us-south-3` |

List the subnets and check that three exist with the names and CIDRs of table 1.

```bash
ibmcloud is subnets
```

Look for `ocp-virt-mz-subnet-us-south-1`, `-2` and `-3` in the `VPC` column.

## Step 7: Check the public gateways

The loop attached each public gateway with `subnet-update --pgw`. The public gateways give the worker nodes outbound internet access, which they need to pull images. List them and check that one exists per zone.

```bash
ibmcloud is public-gateways
```

Look for `ocp-virt-mz-pgw-us-south-1`, `-2` and `-3`, one in each zone.

## Next steps

[Create the supporting services for a multi-zone ROKS-V cluster](33-create-the-supporting-services.md) is the next chapter. To delete the VPC later, follow [Clean up a multi-zone ROKS-V deployment](40-clean-up-a-multi-zone-roks-v-deployment.md).

## Where these come from

- [About IBM Cloud VPC](https://cloud.ibm.com/docs/vpc?topic=vpc-about-vpc)
- [IBM Cloud Kubernetes Service CLI reference](https://cloud.ibm.com/docs/containers?topic=containers-kubernetes-service-cli)
