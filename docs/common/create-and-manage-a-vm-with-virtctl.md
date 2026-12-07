# Create and manage OpenShift Virtualization VMs with virtctl

Install virtctl, create a Fedora VM on the virtualization storage class from the console or a manifest, connect to it, manage its state and live migrate it.

This page applies to ROKS-V and to ROVS. Notes mark the few differences.

By the end of this tutorial you will have:

- `virtctl` installed at the version of your OpenShift Virtualization;
- a Fedora VM with a 30 GiB disk on `ocs-storagecluster-ceph-rbd-virtualization`, running in the `default` namespace;
- optionally, a second network card on the VLAN network `vlan250` (ROKS-V with the dual-NIC network);
- the commands to open the VM console, connect over SSH, list, start, stop and restart VMs, and trigger a live migration.

![The VM fedora-vm in the namespace default has 2 CPUs and 4 GiB of memory. Its root disk is the data volume fedora-vm-dv, 30 GiB on the storage class ocs-storagecluster-ceph-rbd-virtualization, imported from quay.io/containerdisks/fedora:latest. The interface default joins the pod network. The interface vlan250-net joins the network vlan250.](images/create-and-manage-a-vm-with-virtctl.drawio.svg)

[Download the editable diagram](images/create-and-manage-a-vm-with-virtctl.drawio.svg) to open and edit it in draw.io. Grey labels were built in earlier chapters. Bold labels are created here.

1. The VM `fedora-vm` (steps 3, 4 and 6).
2. The data volume `fedora-vm-dv` for its root disk (step 4).
3. The pod network interface `default` (step 4).
4. The VLAN interface `vlan250-net` (step 5).

## Before you begin

- OpenShift Virtualization is installed and `oc get hyperconverged -n openshift-cnv` lists it. On ROKS-V, [Install NMState and OpenShift Virtualization on ROKS-V](../roksv/15-install-nmstate-and-openshift-virtualization.md) does this. On ROVS the managed add-on does it.
- ODF is ready and the storage class `ocs-storagecluster-ceph-rbd-virtualization` exists.
- You are logged in to the cluster with `oc`.
- For step 5 only: [Configure dual-NIC networking for VMs on ROKS-V](../roksv/16-configure-dual-nic-networking-for-vms.md) is done.

## Terms used in this tutorial

- **virtctl:** the command line tool for VM actions such as start, stop, console and migrate.
- **VirtualMachine and VMI:** a VirtualMachine is the VM definition. A VirtualMachineInstance (VMI) is the running copy of it.
- **DataVolume:** a resource that creates a disk and fills it from a source, here a container disk image from a registry.
- **Container disk:** a VM disk image packaged as a container image.
- **Masquerade:** a pod-network interface type where the VM sits behind the pod's address. The VM can start connections out. Nothing outside can start one in.
- **Multus network:** an extra network attached through the Multus plug-in. The VLAN network is attached this way.
- **Live migration:** moving a running VM to another node without stopping it.
- **`krbd:rxbounce`:** a map option of Ceph RBD volumes that prevents CRC and signature errors on some VM I/O patterns. It matters most for Windows VMs.

## Step 1: Install virtctl

`virtctl` must match your OpenShift Virtualization version. The first command reads the version from the installed operator. The next commands download the Linux amd64 binary, make it executable and put it on the path.

```bash
export VIRT_VERSION=$(oc get csv -n openshift-cnv -o jsonpath='{.items[0].spec.version}')

curl -L -o virtctl "https://hyperconverged-cluster-operator-catalog.quay.io/bin/virtctl/${VIRT_VERSION}/virtctl-linux-amd64"
chmod +x virtctl
sudo mv virtctl /usr/local/bin/

virtctl version
```

`virtctl version` prints the version of the tool.

## Step 2: Confirm the VM storage class

Always put VM disks on `ocs-storagecluster-ceph-rbd-virtualization`. It includes the `krbd:rxbounce` map option. The standard `ocs-storagecluster-ceph-rbd` class lacks it and can cause intermittent data integrity errors under load, most of all on Windows VMs.

```bash
oc get storageclass ocs-storagecluster-ceph-rbd-virtualization
```

The class is listed. [Choose an ODF storage class for OpenShift Virtualization VMs](choose-an-odf-storage-class-for-vms.md) explains the classes.

## Step 3: Create a VM from a template in the console

This route works on ROKS-V and ROVS and needs no YAML. In the OpenShift console:

1. Click **Virtualization** in the left navigation.
2. Click **VirtualMachines**, then **Create VirtualMachine**.
3. Select **From template**.
4. Choose a template, such as **Fedora** or **CentOS Stream**.
5. Set a name, such as `my-first-vm`.
6. Under **Storage**, set the storage class to `ocs-storagecluster-ceph-rbd-virtualization`.
7. Adjust CPU and memory.
8. Click **Create VirtualMachine**.

Then start the VM from the VM detail view with **Start**, or run:

```bash
virtctl start my-first-vm -n <namespace>
```

`<namespace>` is the namespace that you created the VM in. The VM starts. To create the VM from a manifest instead, use step 4.

## Step 4: Create a VM from a manifest

The manifest creates a Fedora VM with 2 CPUs and 4 GiB of memory. `running: true` starts it at once. The `dataVolumeTemplates` section creates a 30 GiB disk on the virtualization storage class and fills it from the container disk image `quay.io/containerdisks/fedora:latest`. The interface `default` uses the pod network through masquerade.

```bash
cat << 'EOF' | oc apply -f -
apiVersion: kubevirt.io/v1
kind: VirtualMachine
metadata:
  name: fedora-vm
  namespace: default
spec:
  running: true
  template:
    metadata:
      labels:
        kubevirt.io/vm: fedora-vm
    spec:
      domain:
        devices:
          disks:
            - name: rootdisk
              disk:
                bus: virtio
          interfaces:
            - name: default
              masquerade: {}
        resources:
          requests:
            memory: 4Gi
            cpu: "2"
      networks:
        - name: default
          pod: {}
      volumes:
        - name: rootdisk
          dataVolume:
            name: fedora-vm-dv
  dataVolumeTemplates:
    - metadata:
        name: fedora-vm-dv
      spec:
        storage:
          accessModes:
            - ReadWriteOnce
          resources:
            requests:
              storage: 30Gi
          storageClassName: ocs-storagecluster-ceph-rbd-virtualization
        source:
          registry:
            url: docker://quay.io/containerdisks/fedora:latest
EOF
```

The VM `fedora-vm` is created. The data volume imports the image before the VM boots.

## Step 5: Attach the VM to the VLAN network (ROKS-V)

On ROKS-V, with the network `vlan250` from the dual-NIC chapter, add a second interface to the manifest in step 4. Add the interface under `interfaces` and the network under `networks`:

```yaml
          interfaces:
            - name: default
              masquerade: {}
            - name: vlan250-net
              bridge: {}
      networks:
        - name: default
          pod: {}
        - name: vlan250-net
          multus:
            networkName: vlan250
```

The VM then has two network cards. `default` is the pod network, with outbound access only. `vlan250-net` is the localnet network on VLAN 250. It gets its address from DHCP on the VPC subnet that the VNI is attached to, or from a static address that you set in the guest.

A VM with `vlan250-net` can live migrate within its zone, because the VNI moves with the VM. It cannot migrate across zones, because VNIs are locked to a zone and the secondary connection would be lost. To migrate across zones, drop the secondary network or use a different design.

## Step 6: Check that the VM is running

```bash
oc get vmi fedora-vm -n default
```

The VM instance reaches the phase `Running`. For a VM from step 3, use `oc get vmi my-first-vm -n <namespace>`.

## Step 7: Open the console or connect over SSH

`virtctl console` opens the VM's serial console. `virtctl ssh` connects with SSH. `virtctl expose` creates a NodePort service on port 22 so that SSH can reach the VM from outside the cluster.

```bash
virtctl console <vm-name>
virtctl ssh <user>@<vm-name>
virtctl expose vm <vm-name> --name <vm-name>-ssh --type NodePort --port 22
```

`<vm-name>` is the VM name and `<user>` is a user inside the VM. In the console, the **Console** tab of the VM detail view does the same as the first command.

## Step 8: List, start, stop and restart VMs

```bash
oc get vms

virtctl start <vm-name>
virtctl stop <vm-name>
virtctl restart <vm-name>
```

Add `-n <namespace>` when the VM is not in your current namespace. `oc get vms -A` lists the VMs of all namespaces.

## Step 9: Live migrate a VM

Trigger a live migration by hand with `virtctl migrate`. The VM moves to another node in its zone and keeps running.

```bash
virtctl migrate <vm-name> -n <namespace>
```

Live migration works only between nodes in the same zone. To move a VM to another zone, shut it down, move its volume and restart it in the zone. With `evictionStrategy: LiveMigrate`, the VM migrates by itself when its node drains. The ROVS chapter [Understand multi-zone failure and live migration on ROVS](../rovs/08-understand-multi-zone-failure-and-live-migration.md) explains the boundary.

## Next steps

To see which zone a VM runs in, use [Check the zone layout of an OpenShift Virtualization cluster](verify-the-zone-layout.md). To add nodes for more VMs, use [Add bare metal workers to a ROKS-V or ROVS cluster](add-bare-metal-workers-to-a-cluster.md). To check the cluster that hosts the VMs on ROVS, use [Monitor the health of a ROVS cluster with ibmcloud and oc](../rovs/07-monitor-a-rovs-cluster.md).

## Where these come from

- [Red Hat OpenShift Virtualization documentation](https://docs.redhat.com/en/documentation/openshift_container_platform/4.20/html/virtualization/index)
- [Red Hat: using virtctl](https://docs.redhat.com/en/documentation/openshift_container_platform/4.20/html/virtualization/getting-started#virt-using-the-cli-tools_virt-getting-started)
