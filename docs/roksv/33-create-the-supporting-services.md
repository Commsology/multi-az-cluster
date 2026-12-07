# Create IBM Cloud services for a multi-zone ROKS-V cluster

Create Cloud Object Storage, Key Protect with a root key, an IAM authorization, Secrets Manager, IBM Cloud Logs and IBM Cloud Monitoring for the cluster.

By the end of this tutorial you will have:

- a Cloud Object Storage instance `ocp-virt-mz-cos`, which the cluster uses for its internal image registry;
- a Key Protect instance `ocp-virt-mz-kp` with the root key `ocp-virt-mz-root-key`;
- an IAM authorization that lets OpenShift read Key Protect;
- a Secrets Manager instance `ocp-virt-mz-sm` with the secret group `ocp-virt-mz-secret-group`;
- the IBM Cloud Logs instance `ocp-virt-mz-logging` and the IBM Cloud Monitoring instance `ocp-virt-mz-monitoring`.

![The resource group ocp-virt-mz-rg holds Cloud Object Storage (global) and, in the region us-south, Key Protect with its root key, Secrets Manager with its secret group, IBM Cloud Logs and IBM Cloud Monitoring. An IAM authorization lets the containers-kubernetes service read Key Protect.](images/33-create-the-supporting-services.drawio.svg)

[Download the editable diagram](images/33-create-the-supporting-services.drawio.svg) to open it in draw.io. Bold labels with a number are created in this chapter.

1. The Cloud Object Storage instance (step 1).
2. The Key Protect instance and its root key (steps 2 and 3).
3. The authorization from OpenShift to Key Protect (step 4).
4. The Secrets Manager instance and its secret group (steps 5 and 6).
5. The logging and monitoring instances (steps 7 and 8).

## Before you begin

- You finished [Create a three-zone VPC for a ROKS-V cluster](32-create-the-multi-zone-vpc.md). The variable block from chapter 31 is loaded, including `log`, `wait_for_state`, `REGION` and the service names.
- The commands fill `COS_CRN`, `KP_CRN`, `KP_INSTANCE_ID`, `KP_ROOT_KEY_ID`, `SM_CRN`, `SM_INSTANCE_ID`, `SM_SECRET_GROUP_ID`, `LOGGING_INSTANCE_ID` and `MONITORING_INSTANCE_ID`. Later chapters read them.

## Terms used in this tutorial

- **CRN:** a cloud resource name, the unique identifier of an IBM Cloud resource.
- **Cloud Object Storage (COS):** the IBM Cloud object store. The cluster uses an instance for its internal OpenShift image registry. The instance is global.
- **Key Protect:** the IBM Cloud key management service. It holds the root key that encrypts the worker disks and ODF.
- **Root key:** the customer key in Key Protect. Other keys are wrapped by it.
- **IAM authorization policy:** a rule that lets one service act on another. Here the service `containers-kubernetes` (OpenShift) gets the `Reader` role on the Key Protect instance.
- **Secrets Manager:** the IBM Cloud service that stores and rotates secrets. The cluster registers it for ingress certificates.
- **Secret group:** a folder of secrets in Secrets Manager.
- **IBM Cloud Logs and IBM Cloud Monitoring:** the central logging and the metrics and alerting services.

## Step 1: Create the Cloud Object Storage instance

Create a standard-plan COS instance in the global location. The cluster needs one for the internal OpenShift registry, and chapter 34 passes its CRN to the cluster.

```bash
log "Creating COS instance: ${COS_NAME}"
ibmcloud resource service-instance-create "$COS_NAME" cloud-object-storage standard global \
  -d premium-global-deployment

COS_CRN=$(ibmcloud resource service-instance "$COS_NAME" --output json | jq -r '.[0].crn')
log "COS created: ${COS_CRN}"
```

The last line prints the CRN of the instance.

## Step 2: Create the Key Protect instance

Create a Key Protect instance with the `tiered-pricing` plan in the region. It encrypts the cluster and ODF.

```bash
log "Creating Key Protect: ${KP_NAME}"
ibmcloud resource service-instance-create "$KP_NAME" kms tiered-pricing "$REGION"

KP_CRN=$(ibmcloud resource service-instance "$KP_NAME" --output json | jq -r '.[0].crn')
KP_INSTANCE_ID=$(ibmcloud resource service-instance "$KP_NAME" --output json | jq -r '.[0].guid')
log "Key Protect created: ${KP_INSTANCE_ID}"
```

## Step 3: Create the root key

Point the Key Protect plugin at the region, create the root key and read its ID. The ID goes into the worker disk encryption of the cluster and into the ODF encryption secret.

```bash
log "Creating root key: ${KP_ROOT_KEY_NAME}"
ibmcloud kp region-set "$REGION"
ibmcloud kp key create "$KP_ROOT_KEY_NAME" --instance-id "$KP_INSTANCE_ID"

KP_ROOT_KEY_ID=$(ibmcloud kp keys --instance-id "$KP_INSTANCE_ID" --output json \
  | jq -r ".[] | select(.name==\"${KP_ROOT_KEY_NAME}\") | .id")
log "Root key created: ${KP_ROOT_KEY_ID}"
```

## Step 4: Authorize OpenShift to read Key Protect

Create an IAM authorization policy. The cluster service `containers-kubernetes` then reads the Key Protect instance when it encrypts the worker disks.

```bash
log "Creating IAM authorization policy: containers-kubernetes -> kms"
ibmcloud iam authorization-policy-create containers-kubernetes kms Reader \
  --target-service-instance-id "$KP_INSTANCE_ID"
```

## Step 5: Create Secrets Manager

Create a standard Secrets Manager instance. It takes 5 to 10 minutes to provision. `wait_for_state` checks every 30 seconds, up to 40 times, until the state is `active`.

```bash
log "Creating Secrets Manager: ${SM_NAME}"
ibmcloud resource service-instance-create "$SM_NAME" secrets-manager standard "$REGION"

wait_for_state "Secrets Manager" \
  "ibmcloud resource service-instance ${SM_NAME} --output json | jq -r '.[0].state'" \
  "active" 30 40

SM_CRN=$(ibmcloud resource service-instance "$SM_NAME" --output json | jq -r '.[0].crn')
SM_INSTANCE_ID=$(ibmcloud resource service-instance "$SM_NAME" --output json | jq -r '.[0].guid')
log "Secrets Manager active: ${SM_INSTANCE_ID}"
```

## Step 6: Create the secret group

Create a secret group in the Secrets Manager instance.

```bash
log "Creating secret group: ${SM_SECRET_GROUP}"
ibmcloud secrets-manager secret-group-create \
  --instance-id "$SM_INSTANCE_ID" \
  --name "$SM_SECRET_GROUP" \
  --description "Secret group for OpenShift Virtualization multi-zone cluster"

SM_SECRET_GROUP_ID=$(ibmcloud secrets-manager secret-groups --instance-id "$SM_INSTANCE_ID" --output json \
  | jq -r ".secret_groups[] | select(.name==\"${SM_SECRET_GROUP}\") | .id")
log "Secret group created: ${SM_SECRET_GROUP_ID}"
```

## Step 7: Create the IBM Cloud Logs instance

Create the logging instance with the `standard` plan.

```bash
log "Creating Logging instance: ${LOGGING_NAME}"
ibmcloud resource service-instance-create "$LOGGING_NAME" logs standard "$REGION"

LOGGING_INSTANCE_ID=$(ibmcloud resource service-instance "$LOGGING_NAME" --output json | jq -r '.[0].guid')
log "Logging created: ${LOGGING_INSTANCE_ID}"
```

## Step 8: Create the IBM Cloud Monitoring instance

Create the monitoring instance with the `graduated-tier` plan of the service `sysdig-monitor`.

```bash
log "Creating Monitoring instance: ${MONITORING_NAME}"
ibmcloud resource service-instance-create "$MONITORING_NAME" sysdig-monitor graduated-tier "$REGION"

MONITORING_INSTANCE_ID=$(ibmcloud resource service-instance "$MONITORING_NAME" --output json | jq -r '.[0].guid')
log "Monitoring created: ${MONITORING_INSTANCE_ID}"

log "All supporting services created"
```

The last line prints `All supporting services created`.

## Next steps

[Create a multi-zone ROKS-V cluster with the REST API](34-create-a-multi-zone-cluster-with-the-rest-api.md) uses the COS CRN, the Key Protect instance ID and the root key ID. [Clean up a multi-zone ROKS-V deployment](40-clean-up-a-multi-zone-roks-v-deployment.md) deletes these services.

## Where these come from

- [IBM Cloud Key Protect](https://cloud.ibm.com/docs/key-protect)
- [IBM Cloud Secrets Manager](https://cloud.ibm.com/docs/secrets-manager)
- [IBM Cloud Object Storage](https://cloud.ibm.com/docs/cloud-object-storage)
