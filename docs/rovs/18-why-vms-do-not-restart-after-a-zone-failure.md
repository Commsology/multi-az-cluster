# Why do VMs not restart after a zone failure on ROVS?

VMs stay in Unknown or Terminating until Kubernetes marks the node NotReady, after about 5 minutes. Force-delete a stuck instance only if the node is down.

![After a zone failure the VM instances stay in Unknown or Terminating until Kubernetes marks the node NotReady, after about 5 minutes. The VM controller then restarts them on a node in a surviving zone.](images/18-why-vms-do-not-restart-after-a-zone-failure.drawio.svg)

[Download the editable diagram](images/18-why-vms-do-not-restart-after-a-zone-failure.drawio.svg) to open it in draw.io. Bold labels are what happens to a VM after a zone failure. The grey label is the unreachable node. The numbers in the diagram match this key:

1. The VM instance stays in `Unknown` or `Terminating`.
2. After the node timeout the node controller marks the node `NotReady`.
3. The VM controller restarts the VM on a node in the surviving zone.

## What's happening

After a zone fails, VM instances stay in the `Unknown` or `Terminating` state and do not restart on other nodes.

## Why it's happening

Kubernetes has not yet marked the node `NotReady`. The default node timeout is about 5 minutes. After the timeout, the VM controller reschedules the VMs.

## How to fix it

1. Wait for the node timeout, then check the VM instances:

   ```bash
   oc get vmi -A
   ```

2. If VMs are still stuck and you have confirmed that the node is down, force-delete the stuck instance. Replace `<vmi-name>` and `<namespace>`.

   ```bash
   oc delete vmi <vmi-name> -n <namespace> --force --grace-period=0
   ```

   `--force` and `--grace-period=0` delete the object without waiting for the node to confirm.

[Understand multi-zone failure and live migration](08-understand-multi-zone-failure-and-live-migration.md) explains why a zone failure restarts VMs rather than migrating them.

## Where these come from

- [ROVS limitations](https://cloud.ibm.com/docs/openshift?topic=openshift-rovs-limitations)
- [IBM Cloud OpenShift Virtualization Service documentation](https://cloud.ibm.com/docs/openshift?topic=openshift-openshift-virtualization-service)
