# Install the Migration Toolkit for Virtualization on ROKS-V

Install the Migration Toolkit for Virtualization (MTV) operator and its controller on a ROKS-V cluster to migrate VMs from VMware and other hypervisors.

By the end of this tutorial you will have:

- the namespace `openshift-mtv` with an operator group;
- the MTV operator, subscribed to the channel in `MTV_CHANNEL` (`release-v2.7`);
- a running `ForkliftController` named `forklift-controller`.

The managed ROVS service does not install MTV either. You can install it there from OperatorHub.

This chapter uses the channel `release-v2.7`. The multi-zone chapters and `deploy-roksv.sh` use `release-v2.11`, and the script records that `release-v2.7` is no longer in the operator catalogue. Check the channel before you subscribe.

![In the cluster ocp-virt-cluster, the namespace openshift-mtv holds the MTV operator and the ForkliftController forklift-controller. MTV uses OpenShift Virtualization in the namespace openshift-cnv.](images/17-install-the-migration-toolkit-for-virtualization.drawio.svg)

[Download the editable diagram](images/17-install-the-migration-toolkit-for-virtualization.drawio.svg) to open and edit it in draw.io. Grey labels were built in earlier chapters. Bold labels are created here.

1. The namespace and operator group (step 1).
2. The operator subscription (steps 2 and 3).
3. The `ForkliftController` (steps 4 and 5).

## Before you begin

- [Install NMState and OpenShift Virtualization on ROKS-V](15-install-nmstate-and-openshift-virtualization.md) is done.
- `source ocp-virt.env` has run in this shell, and you are logged in to the cluster with `oc`.

## Terms used in this tutorial

- **MTV:** the Migration Toolkit for Virtualization, which moves VMs from VMware and other hypervisors to OpenShift Virtualization. It is based on the Forklift project.
- **ForkliftController:** the resource that tells the MTV operator to deploy the migration controller.
- **Operator channel:** the update stream of an operator. `release-v2.7` is one MTV release stream.
- **Install plan approval:** `Automatic` installs operator updates in the channel without asking.

## Step 1: Create the namespace and the operator group

The operator group `migration` makes the operator watch only `openshift-mtv`.

```bash
cat << 'EOF' | oc apply -f -
apiVersion: v1
kind: Namespace
metadata:
  name: openshift-mtv
---
apiVersion: operators.coreos.com/v1
kind: OperatorGroup
metadata:
  name: migration
  namespace: openshift-mtv
spec:
  targetNamespaces:
    - openshift-mtv
EOF
```

The namespace and operator group are created.

## Step 2: Subscribe to the MTV operator

The subscription uses the channel from `ocp-virt.env`. The shell fills in `${MTV_CHANNEL}` because the end marker `EOF` is not quoted.

```bash
cat << EOF | oc apply -f -
apiVersion: operators.coreos.com/v1alpha1
kind: Subscription
metadata:
  name: mtv-operator
  namespace: openshift-mtv
spec:
  channel: ${MTV_CHANNEL}
  installPlanApproval: Automatic
  name: mtv-operator
  source: redhat-operators
  sourceNamespace: openshift-marketplace
EOF
```

The subscription `mtv-operator` is created.

## Step 3: Wait for the operator

`-w` keeps the command running and prints each change.

```bash
oc get csv -n openshift-mtv -w
```

Stop it with Ctrl+C when the CSV phase is `Succeeded`.

## Step 4: Deploy the ForkliftController

`olm_managed: true` tells the controller that the operator lifecycle manager manages it.

```bash
cat << 'EOF' | oc apply -f -
apiVersion: forklift.konveyor.io/v1beta1
kind: ForkliftController
metadata:
  name: forklift-controller
  namespace: openshift-mtv
spec:
  olm_managed: true
EOF
```

The resource `forklift-controller` is created.

## Step 5: Verify the deployment

```bash
oc get forkliftcontroller -n openshift-mtv
oc get pods -n openshift-mtv
```

The first command lists `forklift-controller`. The second lists the MTV pods. Run it again until they are running.

## Next steps

Go on to [Verify and scale a ROKS-V cluster](18-verify-and-scale-a-roks-v-cluster.md). To remove MTV, see [Delete a ROKS-V deployment and its IBM Cloud resources](20-clean-up-a-roks-v-deployment.md).

## Where these come from

- [Red Hat Migration Toolkit for Virtualization documentation](https://docs.redhat.com/en/documentation/migration_toolkit_for_virtualization)
- [Red Hat OpenShift Virtualization documentation](https://docs.redhat.com/en/documentation/openshift_container_platform/4.20/html/virtualization/index)
