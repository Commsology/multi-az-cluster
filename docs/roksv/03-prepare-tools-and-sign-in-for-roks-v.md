# Prepare tools and sign in to IBM Cloud for ROKS-V

Install the IBM Cloud CLI with its plug-ins, the OpenShift CLI, Terraform and jq, then sign in and target a resource group and region for a ROKS-V deployment.

By the end of this tutorial you will have:

- the `ibmcloud` command-line interface (CLI) with the `container-service` and `vpc-infrastructure` plug-ins;
- the `oc` and `kubectl` commands in `/usr/local/bin`;
- Terraform and jq installed;
- a CLI session that targets your resource group in the region `eu-de`.

This tutorial builds nothing in your account. Both deployment paths, Terraform and the CLI, start here.

![Four tools are installed on your Linux machine: the IBM Cloud CLI with two plug-ins, oc and kubectl, Terraform and jq. The CLI then signs in and targets a resource group and the region eu-de in your IBM Cloud account.](images/03-prepare-tools-and-sign-in-for-roks-v.drawio.svg)

[Download the editable diagram](images/03-prepare-tools-and-sign-in-for-roks-v.drawio.svg) to open and edit it in draw.io. Bold labels are installed or set in this tutorial. The grey label is your IBM Cloud account.

1. The IBM Cloud CLI with the `container-service` and `vpc-infrastructure` plug-ins (step 1).
2. The `oc` and `kubectl` commands (step 2).
3. Terraform (step 3).
4. jq (step 4).
5. The signed-in CLI session (step 5).

## Before you begin

- You have an IBM Cloud API key. The steps use it as the environment variable `IBMCLOUD_API_KEY`.
- You have a resource group. The steps use `<resource-group-name>` for its name.
- You work on a Linux machine with `sudo`. The commands use `curl`, `tar`, `unzip` and `apt-get`.
- Your IBM Cloud account is allowlisted for the dual-NIC feature, and your user has the IAM roles that [Understand the ROKS-V architecture](01-understand-the-roks-v-architecture.md) lists.

## Terms used in this tutorial

- **IBM Cloud CLI plug-in:** an add-on to `ibmcloud`. `container-service` adds the `ibmcloud oc` commands for clusters. `vpc-infrastructure` adds the `ibmcloud is` commands for VPC resources.
- **`oc`:** the OpenShift command-line interface. It is a superset of `kubectl`.
- **Terraform:** the infrastructure-as-code tool that the Terraform chapters use.
- **jq:** a command-line JSON processor. Later commands pipe CLI output through it.
- **Resource group:** the IBM Cloud container that holds your resources for access control and billing.

## Step 1: Install the IBM Cloud CLI and its plug-ins

The `container-service` plug-in creates and manages the cluster. The `vpc-infrastructure` plug-in creates the VPC.

```bash
curl -fsSL https://clis.cloud.ibm.com/install/linux | sh
```

```bash
ibmcloud plugin install container-service
ibmcloud plugin install vpc-infrastructure
```

Run `ibmcloud plugin list` to check that both plug-ins are listed.

## Step 2: Install the OpenShift CLI

Download the stable `oc` client, unpack it and move `oc` and `kubectl` to a folder on your path.

```bash
curl -LO https://mirror.openshift.com/pub/openshift-v4/clients/ocp/stable/openshift-client-linux.tar.gz
tar -xvf openshift-client-linux.tar.gz
sudo mv oc kubectl /usr/local/bin/
```

Run `oc version --client` to check the install.

## Step 3: Install Terraform

The Terraform chapters need Terraform 1.9.0 or later. Download version 1.9.0, unpack it and move the binary.

```bash
curl -fsSL https://releases.hashicorp.com/terraform/1.9.0/terraform_1.9.0_linux_amd64.zip -o terraform.zip
unzip terraform.zip && sudo mv terraform /usr/local/bin/
```

Run `terraform version` to check that it prints 1.9.0.

## Step 4: Install jq

The CLI chapters pipe JSON output through jq.

```bash
sudo apt-get install -y jq
```

Run `jq --version` to check the install.

## Step 5: Sign in and target a resource group and region

Sign in with the API key, then set the resource group and the region `eu-de` (Frankfurt) as the target of later commands. Bare metal workers are available in the zones `eu-de-1` and `eu-de-2`.

```bash
ibmcloud login --apikey $IBMCLOUD_API_KEY
ibmcloud target -g <resource-group-name> -r eu-de
```

Replace `<resource-group-name>` with your resource group. The output of `ibmcloud target` shows the group and region that you set.

## Next steps

- Terraform path: [Set the Terraform variables for ROKS-V](04-set-terraform-variables-for-roks-v.md).
- CLI path: [Prepare the ROKS-V environment file](10-prepare-the-roks-v-environment.md).

## Where these come from

- [IBM Cloud OpenShift version information](https://cloud.ibm.com/docs/openshift?topic=openshift-openshift_versions)
- [IBM Cloud bare metal profiles](https://cloud.ibm.com/docs/vpc?topic=vpc-bare-metal-servers-profile)
