# Why is the virtualization add-on of my cluster not ready?

Check the add-on state, the parent operator, HyperConverged, NMState, Node Maintenance and the catalogue source in turn to find the failed component.

![The add-on depends on a parent operator, the HyperConverged Cluster Operator, the NMState operator, the Node Maintenance operator and a catalogue source. A failure in any of them stops the add-on from becoming ready.](images/14-why-is-the-add-on-not-ready.drawio.svg)

[Download the editable diagram](images/14-why-is-the-add-on-not-ready.drawio.svg) to open it in draw.io. Bold labels are what the add-on depends on. The numbers in the diagram match this key:

1. Step 1: the add-on state, with `ibmcloud ks cluster addon ls`.
2. Step 2: the parent operator resources.
3. Step 3: the HyperConverged Cluster Operator status.
4. Step 4: the NMState and Node Maintenance operators.
5. Step 5: the catalogue source that the add-on created.

## What's happening

The `openshift-virtualization` add-on does not show a health state of `normal` with a status that starts with `Addon Ready.`, or the virtualization operators are missing.

## Why it's happening

The add-on installs and manages the virtualization stack through a parent operator. A failure in the parent operator, in HCO, in NMState, in Node Maintenance or in the mirrored operator catalogue stops the add-on from becoming ready. The commands in the next section find which one.

## How to fix it

Run the commands in this order. `<cluster-name>` is the name of the cluster.

1. Check the add-on state:

   ```bash
   ibmcloud ks cluster addon ls --cluster <cluster-name>
   ```

2. Check the parent operator resources:

   ```bash
   oc get all -n ibm-openshift-virt-operator
   ```

3. Check the HyperConverged Cluster Operator status:

   ```bash
   oc get hco -n openshift-cnv kubevirt-hyperconverged -o yaml
   ```

4. Check NMState and the Node Maintenance operator:

   ```bash
   oc get csv -n openshift-nmstate
   oc get csv -n openshift-operators | grep node-maintenance
   ```

5. Check the custom catalogue source that the add-on created:

   ```bash
   oc get catalogsource custom-redhat-operators-openshiftvirt -n openshift-marketplace
   ```

You cannot install or repair these operators from OperatorHub, because ROVS blocks it. If a check shows a failed component, read [Troubleshooting virtualization operator install failures](https://cloud.ibm.com/docs/openshift?topic=openshift-ts-virt-operator-install-fails) and contact [IBM Cloud Support](https://cloud.ibm.com/docs/get-support).

Related: [Verify a new ROVS cluster](05-verify-a-new-rovs-cluster.md).

## Where these come from

- [Managing the openshift-virtualization add-on](https://cloud.ibm.com/docs/openshift?topic=openshift-rovs-addon-virtualization)
- [Troubleshooting virtualization operator install failures](https://cloud.ibm.com/docs/openshift?topic=openshift-ts-virt-operator-install-fails)
