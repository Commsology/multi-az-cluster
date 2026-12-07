# Look up ROVS namespaces, commands and IBM Cloud references

The namespaces of a ROVS cluster, the commands that check it and the IBM Cloud and Red Hat pages for ROVS, in one place.

This page is a lookup table. Each command is explained in the chapter that uses it.

![The six namespaces of a ROVS cluster and the component in each: openshift-cnv, openshift-nmstate, openshift-operators, ibm-openshift-virt-operator, openshift-storage and openshift-marketplace.](images/11-look-up-rovs-namespaces-and-commands.drawio.svg)

[Download the editable diagram](images/11-look-up-rovs-namespaces-and-commands.drawio.svg) to open it in draw.io. Bold labels are the namespace of each component. The numbers in the diagram match this key:

1. `openshift-cnv`: OpenShift Virtualization (HCO).
2. `openshift-nmstate`: the NMState operator.
3. `openshift-operators`: the Node Maintenance operator.
4. `ibm-openshift-virt-operator`: the parent add-on operator.
5. `openshift-storage`: ODF and the StorageCluster.
6. `openshift-marketplace`: the mirrored operator catalogue.

## Key namespaces

| Component | Namespace |
|-----------|-----------|
| OpenShift Virtualization (HCO) | `openshift-cnv` |
| NMState operator | `openshift-nmstate` |
| Node Maintenance operator | `openshift-operators` |
| Parent add-on operator | `ibm-openshift-virt-operator` |
| ODF and StorageCluster | `openshift-storage` |

The mirrored operator catalogue is in `openshift-marketplace`.

## Key commands

```bash
# Cluster setup
ibmcloud ks cluster config --cluster <name> --admin
oc get nodes

# Add-on status
ibmcloud ks cluster addon ls --cluster <name>
ibmcloud ks cluster addon get --addon openshift-virtualization --cluster <name>

# Virtualization health
oc get csv -n openshift-cnv
oc get hyperconverged -n openshift-cnv
oc get pods -n openshift-cnv

# ODF health
oc get storagecluster -n openshift-storage
oc get sc | grep ocs

# VM operations
oc get vms -A
virtctl start <vm> -n <ns>
virtctl stop <vm> -n <ns>
virtctl migrate <vm> -n <ns>   # same-zone only
virtctl console <vm> -n <ns>
```

| Command group | Chapter |
|---------------|---------|
| Cluster setup, operator and ODF checks | [Verify a new ROVS cluster](05-verify-a-new-rovs-cluster.md) |
| Add-on status | [Update the openshift-virtualization add-on](06-update-the-openshift-virtualization-add-on.md) |
| Health | [Monitor the health of a ROVS cluster](07-monitor-a-rovs-cluster.md) |
| VM operations | [Create and manage OpenShift Virtualization VMs with virtctl](../common/create-and-manage-a-vm-with-virtctl.md) |

## IBM Cloud troubleshooting topics

- [Troubleshooting virtualization operator install failures](https://cloud.ibm.com/docs/openshift?topic=openshift-ts-virt-operator-install-fails)
- [Troubleshooting clusters](https://cloud.ibm.com/docs/openshift?topic=openshift-debug_clusters)
- [Troubleshooting storage](https://cloud.ibm.com/docs/openshift?topic=openshift-debug_storage)
- [Getting IBM Cloud Support](https://cloud.ibm.com/docs/get-support)

## External references

- [OpenShift Virtualization Service overview (IBM Cloud docs)](https://cloud.ibm.com/docs/openshift?topic=openshift-rovs-overview)
- [Creating a ROVS cluster (IBM Cloud docs)](https://cloud.ibm.com/docs/openshift?topic=openshift-rovs-cluster-create)
- [Managing the openshift-virtualization add-on (IBM Cloud docs)](https://cloud.ibm.com/docs/openshift?topic=openshift-rovs-addon-virtualization)
- [Managing ROVS clusters (IBM Cloud docs)](https://cloud.ibm.com/docs/openshift?topic=openshift-rovs-manage)
- [ROVS limitations (IBM Cloud docs)](https://cloud.ibm.com/docs/openshift?topic=openshift-rovs-limitations)
- [OpenShift Virtualization Service documentation (IBM Cloud docs)](https://cloud.ibm.com/docs/openshift?topic=openshift-openshift-virtualization-service)
- [OpenShift Virtualization documentation (Red Hat)](https://docs.redhat.com/en/documentation/openshift_container_platform/4.21/html/virtualization)
- [VPC subnet planning](https://cloud.ibm.com/docs/openshift?topic=openshift-vpc-subnets)
- [IBM Cloud bare metal worker flavors](https://cloud.ibm.com/docs/openshift?topic=openshift-vpc-flavors)
- [Self-managed path: the ROKS-V guide](../roksv/index.md)

## Next steps

Return to the [ROVS index](index.md).
