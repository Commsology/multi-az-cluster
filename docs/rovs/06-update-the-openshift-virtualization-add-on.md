# Update the openshift-virtualization add-on on a ROVS cluster

Inspect the openshift-virtualization add-on of a ROVS cluster, and move it to a new minor version in the order master, workers, add-on.

The add-on is always on and has no configuration options. Use the CLI to inspect it and to upgrade its version. By the end of this tutorial you will have:

- listed the add-on, its details and the versions on offer;
- upgraded the cluster master, the workers and then the add-on to a new minor version, for example from 4.21 to 4.22;
- seen the error that a disable request returns.

![The upgrade order on a ROVS cluster: first the cluster master, then the worker nodes, then the openshift-virtualization add-on, which updates the operators in openshift-cnv, openshift-nmstate and openshift-operators.](images/06-update-the-openshift-virtualization-add-on.drawio.svg)

[Download the editable diagram](images/06-update-the-openshift-virtualization-add-on.drawio.svg) to open it in draw.io. Grey labels are the cluster as it exists. The bold numbers are the steps that change it: 1 the master (step 4), 2 the workers (step 5), 3 the add-on (step 6).

## Before you begin

- A ROVS cluster is running and verified. [Verify a new ROVS cluster](05-verify-a-new-rovs-cluster.md) does that.
- `<cluster-name>` is the name of the cluster. `<new-version>` is the version you upgrade to. Replace both in each command.

## Terms used in this tutorial

- **Master:** the control plane of the cluster. IBM manages it.
- **Z-stream (patch) update:** an update within one minor version. The add-on applies it by itself on the `stable` channel.
- **Minor version upgrade:** a change of the second version number, for example 4.21 to 4.22.
- **Worker reload:** a restart of a worker that reinstalls its operating system and keeps the server. A worker replace deletes the server and provisions a new one.

## Step 1: List the add-ons

List all add-ons of the cluster, then read one in detail.

```bash
ibmcloud ks cluster addon ls --cluster <cluster-name>
ibmcloud ks cluster addon get --addon openshift-virtualization --cluster <cluster-name>
```

The first command lists each add-on with its version and health. The second shows the details of `openshift-virtualization`.

## Step 2: List the available add-on versions

```bash
ibmcloud ks cluster addon versions --addon openshift-virtualization
```

The output lists the versions that you can move the add-on to.

## Step 3: Know what updates by itself

Patch updates (Z-stream) apply automatically on the `stable` channel. IBM gives at least one week of advance notice before the production rollout. A patch update needs none of steps 4 to 6.

A minor version upgrade, for example 4.21 to 4.22, is manual and follows steps 4, 5 and 6 in this order: master, workers, add-on. Updating the add-on before the cluster upgrade is not supported.

## Step 4: Upgrade the cluster master

```bash
ibmcloud ks cluster master update --cluster <cluster-name> --version <new-version>
```

The command starts the master upgrade. Check the cluster state with `ibmcloud ks cluster get --cluster <cluster-name>` until the master is `Ready` again.

## Step 5: Update the worker nodes

Update every worker node after the master. On a bare metal worker, reload keeps the server and its local NVMe disks:

```bash
ibmcloud ks worker reload --worker <worker-id>
```

`<worker-id>` is a worker ID from `ibmcloud ks workers --cluster <cluster-name>`. A worker replace deletes the server, so its ODF disks are lost and Ceph must rebuild a full copy of that worker's data. Reload one worker at a time and wait until it is `Ready` before the next.

## Step 6: Update the add-on

After the cluster upgrade completes, update the add-on to the matching version.

```bash
ibmcloud ks cluster addon update openshift-virtualization \
  --cluster <cluster-name> \
  --version <new-version>
```

Run `ibmcloud ks cluster addon ls --cluster <cluster-name>` to read the new version and the health state.

## Step 7: Check that disabling the add-on is refused

The add-on cannot be disabled. This command returns an error on a ROVS cluster:

```bash
ibmcloud ks cluster addon disable openshift-virtualization --cluster <cluster-name>
```

```text
FAILED: disabling this add-on is not supported on Virtualization Service clusters
```

## Next steps

Next, [monitor the health of the cluster](07-monitor-a-rovs-cluster.md).

## Where these come from

- [Managing the openshift-virtualization add-on](https://cloud.ibm.com/docs/openshift?topic=openshift-rovs-addon-virtualization)
- [Managing ROVS clusters](https://cloud.ibm.com/docs/openshift?topic=openshift-rovs-manage)
