# Add bare metal workers to a ROKS-V or ROVS cluster

Add bare metal workers to a ROKS-V or ROVS cluster: resize a pool, add a zone or create a pool, then check that nodes join and ODF finds the drives.

By the end of this tutorial you will have:

- a list of the cluster's workers and worker pools;
- more workers in an existing zone, from a resized pool;
- optionally, a new zone with its own subnet and public gateway, added to the worker pool;
- optionally, a dedicated worker pool;
- nodes that show their zone and rack labels, and new `localblock` volumes and OSDs from the new drives.

This page applies to ROKS-V and ROVS. The commands use the ROKS-V variables from `ocp-virt.env`. On ROVS, replace each variable with your value: `$CLUSTER_NAME` is the cluster name, `$ZONE` is the zone, `$SUBNET_ID` is the subnet ID and the pool name is the one you chose. [Remove a bare metal worker from a ROKS-V or ROVS cluster](remove-a-bare-metal-worker-from-a-cluster.md) covers the reverse.

![In the VPC ocp-virt-vpc, the zone eu-de-2 has the subnet ocp-virt-subnet and its workers, and the pool grows to 3 workers per zone. The new zone eu-de-1 has the subnet ocp-virt-subnet-eu-de-1 (10.240.1.0/24), the public gateway ocp-virt-pgw-eu-de-1 and a new worker. ODF finds the NVMe drives of the new workers.](images/add-bare-metal-workers-to-a-cluster.drawio.svg)

[Download the editable diagram](images/add-bare-metal-workers-to-a-cluster.drawio.svg) to open and edit it in draw.io. Grey labels were built in earlier chapters. Bold labels are created here.

1. A third worker in zone `eu-de-2`, from the resize (step 2).
2. The subnet in the new zone (step 3).
3. The public gateway in the new zone (step 3).
4. A worker in the new zone, from `zone add` (step 4).
5. New OSDs from the new drives (step 7).

## Before you begin

- The cluster is running, and you are logged in with `ibmcloud` and `oc`.
- Your account has quota for bare metal servers.
- On ROKS-V, run `source ocp-virt.env`. The commands use `ibmcloud oc`. On ROVS, `ibmcloud ks` is the same command set.
- On ROVS, every worker pool must use a bare metal flavor with the `openshift-vs` tag. Check that a zone offers the flavor with `ibmcloud ks flavors --zone <zone> --provider vpc-gen2 | grep metal`, and that it has a free server with `ibmcloud is bare-metal-server-profiles`. The second command writes the flavor with hyphens, for example `bx2d-metal-96x384`, and its `Available capacity in zones` column lists the zones with a free server.
- On a single-zone cluster, a new node belongs in the same zone as the existing nodes.

## Terms used in this tutorial

- **Worker pool:** a set of workers of one flavor. A pool has a size per zone.
- **Size per zone:** the number of workers that the pool keeps in each of its zones.
- **Failure domain:** the unit that Ceph spreads copies across. ROKS-V single-zone clusters use racks. Multi-zone clusters use zones.
- **Rack label:** the node label `topology.rook.io/rack`. IBM Cloud assigns it to bare metal nodes automatically.
- **`localblock` PV:** a volume for one NVMe drive. ODF turns each one it uses into an OSD.
- **Address prefix:** the address range that a zone of the VPC may use.

## Step 1: Check the current workers and worker pools

```bash
ibmcloud oc workers --cluster $CLUSTER_NAME
ibmcloud oc worker-pools --cluster $CLUSTER_NAME
ibmcloud oc worker-pool get --cluster $CLUSTER_NAME --worker-pool default
```

The first command lists the workers. The second lists the pools. The third shows the details of the pool `default`.

## Step 2: Add workers to an existing pool

Resize the pool. `--size-per-zone` is the new number of workers in each zone. Setting it to 3 on a pool of 2 adds one worker in every zone of the pool. In a multi-zone cluster, add the same number to each zone. Unbalanced zones limit the ODF capacity to that of the smallest zone.

On ROKS-V, the new node gets the `br-eth1` and `vpc-vlans` network policies from NMState automatically. The second network card comes with the worker.

```bash
ibmcloud oc worker-pool resize \
  --cluster $CLUSTER_NAME \
  --worker-pool default \
  --size-per-zone 3

watch -n 30 "ibmcloud oc workers --cluster $CLUSTER_NAME"
```

Bare metal servers take 30 to 60 minutes to provision on ROKS-V and 30 to 90 minutes on ROVS. Stop the `watch` with Ctrl+C when the new worker is ready. On ROVS, `ibmcloud ks worker-pool resize` with `--worker-pool <pool-name>` does the same.

## Step 3: Create a subnet and a public gateway in a new zone

To spread a cluster across zones, give the new zone its own address prefix, subnet and public gateway first. The example adds the zone `eu-de-1`. On ROVS, prepare the subnet in the same way and note its ID for step 4.

```bash
NEW_ZONE="eu-de-1"
NEW_SUBNET_NAME="${NAME_PREFIX}-subnet-${NEW_ZONE}"
NEW_SUBNET_CIDR="10.240.1.0/24"
NEW_ADDR_PREFIX_NAME="${NAME_PREFIX}-addr-prefix-${NEW_ZONE}"

ibmcloud is vpc-address-prefix-create $NEW_ADDR_PREFIX_NAME $VPC_ID $NEW_ZONE $NEW_SUBNET_CIDR

ibmcloud is subnet-create $NEW_SUBNET_NAME $VPC_ID \
  --zone $NEW_ZONE \
  --ipv4-cidr-block $NEW_SUBNET_CIDR

NEW_SUBNET_ID=$(ibmcloud is subnets --output json | jq -r ".[] | select(.name==\"$NEW_SUBNET_NAME\") | .id")

NEW_PGW_NAME="${NAME_PREFIX}-pgw-${NEW_ZONE}"
ibmcloud is public-gateway-create $NEW_PGW_NAME $VPC_ID $NEW_ZONE
NEW_PGW_ID=$(ibmcloud is public-gateways --output json | jq -r ".[] | select(.name==\"$NEW_PGW_NAME\") | .id")
ibmcloud is subnet-update $NEW_SUBNET_ID --pgw $NEW_PGW_ID
```

The new zone has the subnet `ocp-virt-subnet-eu-de-1` with the range `10.240.1.0/24` and the gateway `ocp-virt-pgw-eu-de-1` attached.

## Step 4: Add the new zone to the worker pool

`zone add vpc-gen2` adds the zone and its subnet to the pool. IBM Cloud then provisions the number of workers in the pool's `size-per-zone` setting in the new zone. ODF finds the new node's NVMe drives and adds them to the Ceph cluster.

```bash
ibmcloud oc zone add vpc-gen2 \
  --cluster $CLUSTER_NAME \
  --worker-pool default \
  --zone $NEW_ZONE \
  --subnet-id $NEW_SUBNET_ID

watch -n 30 "ibmcloud oc workers --cluster $CLUSTER_NAME"
```

The new zone appears in the worker list, and a worker is provisioned. The commands `ibmcloud oc zone add classic` and `ibmcloud oc zone network-set` apply to Classic clusters only. Do not use them on a VPC cluster.

## Step 5: Create a dedicated worker pool (alternative)

A separate pool gives more control. The first command creates the pool with the flavor from `BM_FLAVOR`. The second adds a zone to it. On ROVS, use a flavor that has the `openshift-vs` tag.

```bash
NEW_POOL_NAME="odf-workers"

ibmcloud oc worker-pool create vpc-gen2 \
  --cluster $CLUSTER_NAME \
  --name $NEW_POOL_NAME \
  --flavor $BM_FLAVOR \
  --size-per-zone 1 \
  --operating-system RHCOS

ibmcloud oc zone add vpc-gen2 \
  --cluster $CLUSTER_NAME \
  --worker-pool $NEW_POOL_NAME \
  --zone $ZONE \
  --subnet-id $SUBNET_ID

watch -n 30 "ibmcloud oc workers --cluster $CLUSTER_NAME --worker-pool $NEW_POOL_NAME"
```

The pool `odf-workers` gets one worker per zone.

## Step 6: Check that the nodes join the cluster

List the nodes until the new ones are `Ready`. Rack assignment is automatic. The labels show each node's zone and rack.

```bash
oc get nodes -w

oc get nodes -L topology.kubernetes.io/zone,topology.rook.io/rack

NEW_NODE=$(oc get nodes --no-headers | tail -1 | awk '{print $1}')
oc describe node $NEW_NODE | grep -A5 "Labels:"
```

The second command prints the zone and rack of every node. The example from a single-zone cluster, as the ROKS-V guide shows it, adds a fourth worker to an existing rack:

```text
NAME          STATUS   ZONE       RACK
worker-1      Ready    eu-de-2   rack0
worker-2      Ready    eu-de-2   rack1
worker-3      Ready    eu-de-2   rack2
worker-4      Ready    eu-de-2   rack0  (new node added to existing rack)
```

With a rack failure domain, the smallest rack limits the ODF capacity. On multi-zone ROVS clusters, `oc get nodes -L topology.kubernetes.io/zone` shows the zone of each node.

## Step 7: Check that ODF finds the new drives

If `autoDiscoverDevices` is `true`, which is the default on ROVS and in the ROKS-V settings, ODF finds the NVMe drives of new nodes by itself. The commands show the new `localblock` volumes, the StorageCluster status, the OSD count and Ceph's rebalancing.

```bash
oc get pv | grep localblock

oc get storagecluster ocs-storagecluster -n openshift-storage -o yaml | grep -A20 'status:'

oc get pods -n openshift-storage -l app=rook-ceph-osd --no-headers | wc -l

TOOLS_POD=$(oc get pods -n openshift-storage -l app=rook-ceph-tools -o name | head -1)
oc -n openshift-storage exec -it $TOOLS_POD -- ceph status
oc -n openshift-storage exec -it $TOOLS_POD -- ceph osd tree
```

One `localblock` volume exists for each NVMe drive. The OSD count rises. `ceph status` shows the rebalancing while Ceph moves data to the new OSDs.

## Next steps

To check where the nodes sit, use [Check the zone layout of an OpenShift Virtualization cluster](verify-the-zone-layout.md). To remove a node, use [Remove a bare metal worker from a ROKS-V or ROVS cluster](remove-a-bare-metal-worker-from-a-cluster.md). For the sizes of the new storage, see [Choose an ODF storage class for OpenShift Virtualization VMs](choose-an-odf-storage-class-for-vms.md).

## Where these come from

- [IBM Cloud Kubernetes Service CLI reference](https://cloud.ibm.com/docs/containers?topic=containers-kubernetes-service-cli)
- [IBM Cloud: deploying ODF on VPC clusters](https://cloud.ibm.com/docs/openshift?topic=openshift-deploy-odf-vpc)
- [ODF scaling for bare metal](https://docs.redhat.com/en/documentation/red_hat_openshift_data_foundation/4.17/html/scaling_storage/scaling_storage_of_bare_metal_openshift_data_foundation_cluster)
