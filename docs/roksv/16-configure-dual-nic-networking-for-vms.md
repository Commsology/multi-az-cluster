# Configure dual-NIC networking for VMs on ROKS-V

Put the second network card of every bare metal worker into an OVS bridge and offer it to VMs as a localnet network on VLAN 250.

By the end of this tutorial you will have:

- an OVS bridge `br-eth1` on every worker, with `eth1` as its port;
- a bridge mapping that names the physical network `vpc-vlans` and points it at `br-eth1`;
- a `ClusterUserDefinedNetwork` named `vlan250`, a secondary localnet network on VLAN 250, that VMs in the `default` namespace can join;
- checks that show the bridge on each worker and two network cards per worker.

![On each of the two workers in zone eu-de-2, the card eth1 is the only port of the OVS bridge br-eth1. The bridge mapping vpc-vlans connects br-eth1 to the cluster user-defined network vlan250, VLAN 250, which VMs in the namespace default use. The NMState handler applies the two policies.](images/16-configure-dual-nic-networking-for-vms.drawio.svg)

[Download the editable diagram](images/16-configure-dual-nic-networking-for-vms.drawio.svg) to open and edit it in draw.io. Grey labels were built in earlier chapters. Bold labels are created here.

1. The policy `br-eth1` that builds the bridge (step 1).
2. The policy `vpc-vlans` that maps the physical network to the bridge (step 2).
3. The localnet network `vlan250` (step 4).

## Before you begin

- [Create a ROKS-V cluster on bare metal workers](12-create-a-roks-v-cluster.md) is done. OpenShift is 4.20 or later, and every worker reports `eth0` and `eth1`.
- [Install NMState and OpenShift Virtualization on ROKS-V](15-install-nmstate-and-openshift-virtualization.md) is done. The `nmstate-handler` daemon set is rolled out.
- `source ocp-virt.env` has run. `VNI_UDN_NAME`, `VNI_LOCALNET_NAME` and `VNI_VLAN_ID` are set.

`eth1` comes with every bare metal worker on OpenShift 4.20 and later. No separate VNI subnet and no `ibmcloud ks vni attach` call is needed.

## Terms used in this tutorial

- **NNCP:** a NodeNetworkConfigurationPolicy. NMState applies it on every node that matches it.
- **NNCE:** a NodeNetworkConfigurationEnactment, the record of one policy on one node.
- **OVS bridge:** a virtual switch (Open vSwitch) on the node. Ports connect network cards and VMs to it.
- **Bridge mapping:** a link between a physical network name (`vpc-vlans`) and an OVS bridge (`br-eth1`). OVN-Kubernetes reads the mapping.
- **ClusterUserDefinedNetwork (CUDN):** a cluster-wide extra network for pods and VMs, built from a definition that you write.
- **Localnet:** a network topology that connects VMs straight to the physical network through a bridge.
- **Secondary network:** a network a VM uses in addition to its pod network. A localnet network cannot be a VM's primary network.
- **VLAN access mode:** all traffic from the VM is tagged with the VLAN ID that you give.

## Step 1: Apply the OVS bridge policy on eth1

The policy `br-eth1` creates an OVS bridge named `br-eth1` with `eth1` as its port. `allow-extra-patch-ports: true` lets OVN-Kubernetes add its own ports to the bridge. `stp: false` turns off the spanning tree protocol.

```bash
cat << 'EOF' | oc apply -f -
apiVersion: nmstate.io/v1
kind: NodeNetworkConfigurationPolicy
metadata:
  name: br-eth1
spec:
  desiredState:
    interfaces:
    - name: br-eth1
      description: A dedicated OVS bridge with a NIC as a port
      type: ovs-bridge
      state: up
      bridge:
        allow-extra-patch-ports: true
        options:
          stp: false
        port:
        - name: eth1
EOF
```

The policy `br-eth1` is created.

## Step 2: Apply the OVN bridge mapping policy

The policy `vpc-vlans` tells OVN-Kubernetes that the physical network `vpc-vlans` is the bridge `br-eth1`. The name must match `VNI_LOCALNET_NAME`.

```bash
cat << 'EOF' | oc apply -f -
apiVersion: nmstate.io/v1
kind: NodeNetworkConfigurationPolicy
metadata:
  name: vpc-vlans
spec:
  desiredState:
    ovn:
      bridge-mappings:
      - localnet: vpc-vlans
        bridge: br-eth1
        state: present
EOF
```

The policy `vpc-vlans` is created.

## Step 3: Wait until both policies are available on every worker

The loop waits for each policy to report the `Available` condition as `True`. Then `oc get nnce` lists the result for each node.

```bash
for policy in br-eth1 vpc-vlans; do
  echo "Waiting for NNCP $policy ..."
  until [ "$(oc get nncp $policy -o jsonpath='{.status.conditions[?(@.type=="Available")].status}')" = "True" ]; do
    sleep 10
    oc get nncp $policy
  done
done

oc get nnce
```

The loop ends when both policies are available. `oc get nnce` shows one enactment for each policy and node.

## Step 4: Create the localnet network

The `ClusterUserDefinedNetwork` offers VLAN 250 to the namespace `default`. Its settings are:

- `topology: Localnet` and `role: Secondary` make a secondary localnet network.
- `physicalNetworkName` names the mapping from step 2.
- `ipam: Disabled` means OpenShift does not assign addresses on this network.
- `vlan` with `mode: Access` and `id` tags all traffic with the VLAN ID.

```bash
cat << EOF | oc apply -f -
apiVersion: k8s.ovn.org/v1
kind: ClusterUserDefinedNetwork
metadata:
  name: ${VNI_UDN_NAME}
spec:
  namespaceSelector:
    matchExpressions:
    - key: kubernetes.io/metadata.name
      operator: In
      values:
      - default
  network:
    topology: Localnet
    localnet:
      role: Secondary
      physicalNetworkName: ${VNI_LOCALNET_NAME}
      ipam:
        mode: Disabled
      vlan:
        mode: Access
        access:
          id: ${VNI_VLAN_ID}
EOF

oc get clusteruserdefinednetwork ${VNI_UDN_NAME} -o yaml
```

`role: Secondary` is required, because a localnet network cannot be a VM's primary network. To let VMs in other namespaces use the network, change the `namespaceSelector`.

## Step 5: Verify the networking

Check the policies, the network, the NMState pods, the bridge on each worker and the network cards that ROKS reports for each worker.

```bash
oc get nncp

oc get clusteruserdefinednetwork ${VNI_UDN_NAME}

oc get pods -n openshift-nmstate

for n in $(oc get nodes -o name); do
  echo "=== $n ==="
  oc debug $n -- chroot /host ip -br link show br-eth1 || echo "MISSING"
done

ibmcloud oc workers --cluster $CLUSTER_NAME --output json | jq '.[] | {id, nics: .networkInterfaces}'
```

Both policies are `Available`, the network is ready, and the NMState pods are running. No node prints `MISSING`. Each worker reports two network cards: a primary and a secondary.

## Live migration of VMs on this network

VMs on this localnet secondary network can live migrate within their zone. This cluster has one zone, so cross-zone migration does not apply. If you add zones later, treat localnet VMs as locked to their zone.

## Next steps

When a new bare metal worker joins, NMState applies `br-eth1` and `vpc-vlans` to it automatically. Create a VM with a VLAN 250 interface in [Create and manage OpenShift Virtualization VMs with virtctl](../common/create-and-manage-a-vm-with-virtctl.md). Go on to [Install the Migration Toolkit for Virtualization](17-install-the-migration-toolkit-for-virtualization.md).

## Where these come from

- [VNI management for OpenShift Virtualization](https://cloud.ibm.com/docs/openshift?topic=openshift-vni-virtualization)
- [Red Hat OpenShift Virtualization documentation](https://docs.redhat.com/en/documentation/openshift_container_platform/4.20/html/virtualization/index)
