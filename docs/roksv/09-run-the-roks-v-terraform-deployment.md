# Run the ROKS-V Terraform deployment and get kubeconfig

Initialize, validate, plan and apply the ROKS-V Terraform files, fetch the cluster kubeconfig, and see what Terraform leaves for you to apply afterwards.

By the end of this tutorial you will have:

- a validated Terraform configuration and a plan for the whole deployment;
- a bare metal OpenShift cluster with ODF, the Virtualization operator and MTV, created by `terraform apply`;
- your `oc` session connected to the cluster as the admin user;
- the list of resources that Terraform does not manage: the NMState Operator, the two network policies and the `ClusterUserDefinedNetwork`.

![The terraform commands create the network and services, the cluster with ODF and the operators. The NMState Operator, the node network policies and the ClusterUserDefinedNetwork are applied afterwards.](images/09-run-the-roks-v-terraform-deployment.drawio.svg)

[Download the editable diagram](images/09-run-the-roks-v-terraform-deployment.drawio.svg) to open it in draw.io. Grey labels were written in the earlier chapters. Bold labels are the commands of this chapter and what they create. The numbers match the steps: 1 is `terraform init`, 2 `terraform validate`, 3 `terraform plan`, 4 `terraform apply`, 5 the kubeconfig command and 6 the manifests that you apply after the apply.

## Before you begin

- You finished [Set the Terraform variables](04-set-terraform-variables-for-roks-v.md), [Create the network and services](05-create-the-roks-v-network-and-services-with-terraform.md), [Create the cluster and ODF](06-create-the-roks-v-cluster-and-odf-with-terraform.md) and [Install the operators](07-install-the-operators-with-terraform.md). `main.tf`, `variables.tf`, `outputs.tf` and `terraform.tfvars` are in one folder.
- You created `outputs.tf` in [Create the Terraform outputs for a ROKS-V deployment](08-create-the-roks-v-terraform-outputs.md). Step 5 reads one of its outputs.
- Run every command in that folder.

## Terms used in this tutorial

- **`terraform init`:** downloads the providers that `main.tf` names and prepares the folder.
- **`terraform plan`:** lists what Terraform would create, change or delete, without doing it.
- **`terraform apply`:** creates the resources in the plan.
- **kubeconfig:** the file that holds the cluster address and credentials for `oc`.
- **NNCP (`NodeNetworkConfigurationPolicy`):** the NMState manifest that sets node network configuration.
- **ClusterUserDefinedNetwork:** the OVN-Kubernetes network that exposes the Localnet to VMs.

## Step 1: Initialize Terraform

Download the providers.

```bash
terraform init
```

The command prepares the folder and installs the `ibm`, `kubernetes`, `helm`, `null` and `time` providers.

## Step 2: Validate the configuration

Check the syntax of the files.

```bash
terraform validate
```

## Step 3: Plan the deployment

List every resource that the apply would create, using the values of `terraform.tfvars`.

```bash
terraform plan -var-file="terraform.tfvars"
```

Read the plan before you apply. It lists the VPC, subnet, public gateway, service instances, cluster, add-ons and operator resources.

## Step 4: Apply the deployment

Create everything. A bare metal cluster takes 2 to 3 hours. The cluster resource allows 3 hours to create and 2 hours to delete, and the ODF add-on allows 2 hours to create.

```bash
terraform apply -var-file="terraform.tfvars"
```

## Step 5: Get the kubeconfig

The output `kubeconfig_command` holds the command that fetches the kubeconfig as admin. Run it with `$(...)`.

```bash
$(terraform output -raw kubeconfig_command)
```

The command runs `ibmcloud oc cluster config --cluster <cluster name> --admin`, so `oc` now talks to the new cluster.

## Step 6: Apply what Terraform does not manage

Terraform does **not** manage the NMState Operator, the `br-eth1` and `vpc-vlans` policies (NNCPs), or the `ClusterUserDefinedNetwork`. After `terraform apply` succeeds, apply those manifests to the new cluster:

- Install the NMState Operator in [Install NMState and OpenShift Virtualization](15-install-nmstate-and-openshift-virtualization.md).
- Apply the NNCPs and the `ClusterUserDefinedNetwork` in [Configure dual-NIC networking for VMs](16-configure-dual-nic-networking-for-vms.md).

The `eth1` interface comes with each bare metal worker. Nothing else is needed at the VPC layer.

## Next steps

- [Verify and scale a ROKS-V cluster](18-verify-and-scale-a-roks-v-cluster.md).
- To remove everything, see [Delete a ROKS-V deployment and its IBM Cloud resources](20-clean-up-a-roks-v-deployment.md).

## Where these come from

- [Terraform IBM provider: ibm_container_addons](https://registry.terraform.io/providers/IBM-Cloud/ibm/latest/docs/resources/container_addons)
- [Terraform IBM modules: OCP Virtualization](https://github.com/terraform-ibm-modules/terraform-ibm-ocp-virtualization)
