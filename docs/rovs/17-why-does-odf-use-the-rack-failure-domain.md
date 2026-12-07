# Why does ODF use the rack failure domain instead of zone?

ODF picks its failure domain from node labels when it is deployed. If all nodes were in one zone then, it can pick rack. IBM support corrects it.

![Two ODF deployments. With all nodes in one zone, the StorageCluster has failureDomain rack, and IBM Cloud Support corrects it. With nodes in three zones, it has failureDomain zone.](images/17-why-does-odf-use-the-rack-failure-domain.drawio.svg)

[Download the editable diagram](images/17-why-does-odf-use-the-rack-failure-domain.drawio.svg) to open it in draw.io. Bold labels are the failure domain that ODF picks. The numbers in the diagram match this key:

1. ODF picked `rack` because all nodes were in one zone when it was deployed.
2. ODF picked `zone` because the nodes were in three zones. No action is needed.
3. IBM Cloud Support corrects a `rack` failure domain. You cannot change it yourself.

## What's happening

The ODF StorageCluster reports the failure domain `rack`, not `zone`, on a cluster that is meant to span zones.

## Why it's happening

ODF selects the failure domain from the node topology labels at the time the StorageCluster is deployed. When all nodes were in the same zone at that time, ODF can default to rack-based failure domains. The cluster was then not properly multi-zoned when ODF was initialised.

## How to fix it

1. Read the failure domain:

   ```bash
   oc get storagecluster ocs-storagecluster -n openshift-storage -o yaml | grep failureDomain
   ```

2. If the result is `zone`, no action is needed.
3. If the result is `rack`, open an IBM Cloud support case. Correcting the ODF failure domain after the first deployment needs IBM support.

[Verify the zone layout](../common/verify-the-zone-layout.md) shows the matching `jsonpath` check and how to read the OSD tree.

## Where these come from

- [Getting IBM Cloud Support](https://cloud.ibm.com/docs/get-support)
- [OpenShift Virtualization Service overview](https://cloud.ibm.com/docs/openshift?topic=openshift-rovs-overview)
