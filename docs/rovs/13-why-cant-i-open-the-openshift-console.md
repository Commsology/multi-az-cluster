# Why can't I open the console of a new ROVS cluster?

The console is not available until the cluster master status is `Ready`. This can take up to 45 minutes after you create the cluster.

![Opening the console of a new cluster. The browser reaches the web console only after the cluster master is Ready, which can take up to 45 minutes. The ibmcloud ks cluster get command shows the master status.](images/13-why-cant-i-open-the-openshift-console.drawio.svg)

[Download the editable diagram](images/13-why-cant-i-open-the-openshift-console.drawio.svg) to open it in draw.io. Bold labels are what you open and what you check. The numbers in the diagram match this key:

1. The browser that opens the console URL.
2. The OpenShift web console. It is not available until the master is `Ready`.
3. The cluster master. Provisioning takes up to 45 minutes.
4. The command that reads the cluster state and master status.

## What's happening

The OpenShift web console of a ROVS cluster does not open, soon after you created the cluster.

## Why it's happening

The master is not `Ready` yet. Master provisioning can take up to 45 minutes.

## How to fix it

1. Read the cluster state and the master status:

   ```bash
   ibmcloud ks cluster get --cluster <cluster-name> | grep -E "State|Master"
   ```

   `<cluster-name>` is the name of the cluster.

2. Wait until the master status shows `Ready`, then open the console again.

Related: [Verify a new ROVS cluster](05-verify-a-new-rovs-cluster.md).

## Where these come from

- [Creating a ROVS cluster](https://cloud.ibm.com/docs/openshift?topic=openshift-rovs-cluster-create)
- [Troubleshooting clusters](https://cloud.ibm.com/docs/openshift?topic=openshift-debug_clusters)
