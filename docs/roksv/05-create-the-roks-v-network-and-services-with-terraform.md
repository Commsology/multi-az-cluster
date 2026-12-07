# Create the ROKS-V network and services with Terraform

Write the first part of main.tf: the providers, a VPC with a subnet and public gateway, and the storage, key, secrets and logging services.

By the end of this tutorial you will have, in `main.tf`:

- the Terraform and IBM provider settings;
- a VPC `ocp-virt-vpc` with manual address prefix management, one address prefix and one subnet in a single zone;
- a public gateway attached to the subnet;
- a Cloud Object Storage instance, a Key Protect instance with a root key and an authorization policy, a Secrets Manager instance with a secret group, an IBM Cloud Logs instance and an IBM Cloud Monitoring instance.

Nothing is created in IBM Cloud yet: [Run the ROKS-V Terraform deployment](09-run-the-roks-v-terraform-deployment.md) applies the whole file.

![Terraform main.tf creates the VPC ocp-virt-vpc with a subnet and public gateway in zone eu-de-2, and the Object Storage, Key Protect, Secrets Manager, Logs and Monitoring instances.](images/05-create-the-roks-v-network-and-services-with-terraform.drawio.svg)

[Download the editable diagram](images/05-create-the-roks-v-network-and-services-with-terraform.drawio.svg) to open it in draw.io. Bold labels are created in this chapter. The numbers match the steps: 1 is the provider settings (step 1), 2 the VPC (step 2), 3 the subnet and its address prefix (step 3), 4 the public gateway (step 4), 5 Object Storage (step 5), 6 Key Protect (step 6), 7 Secrets Manager (step 7) and 8 Logs and Monitoring (step 8).

## Before you begin

- You finished [Set the Terraform variables for ROKS-V](04-set-terraform-variables-for-roks-v.md). The folder `ocp-virt-terraform` holds `variables.tf` and `terraform.tfvars`.
- Every block in the steps goes into `main.tf`, one after the other, in the order of the steps.

## Terms used in this tutorial

- **Provider:** a Terraform plug-in that talks to one platform. `ibm` talks to IBM Cloud, `kubernetes` and `helm` talk to the cluster, `null` runs local commands and `time` adds waits.
- **Address prefix:** the range of addresses that a VPC zone owns. A subnet must fit inside one. With `address_prefix_management = "manual"` the VPC creates none by itself.
- **Public gateway:** a VPC resource that gives the instances of a subnet outbound access to the internet.
- **Cloud Object Storage (COS):** the IBM Cloud object store. The cluster uses it for the OpenShift internal registry.
- **Key Protect:** the IBM Cloud key management service. Its root key encrypts the cluster and ODF.
- **Authorization policy:** an IAM rule that lets one service use another. This one lets the cluster service read Key Protect.
- **Secrets Manager:** the IBM Cloud service that stores and rotates secrets. A secret group collects secrets.
- **IBM Cloud Logs and IBM Cloud Monitoring:** the central logging service, and the metrics and alerting service (`sysdig-monitor`).

## Step 1: Configure the providers

Create `main.tf` with the Terraform version, the five required providers and the IBM provider settings. The IBM provider reads the API key and the region from the variables of the previous chapter. Terraform 1.9.0 or later and IBM provider 1.70.0 or later are required.

```hcl
terraform {
  required_version = ">= 1.9.0"

  required_providers {
    ibm = {
      source  = "IBM-Cloud/ibm"
      version = ">= 1.70.0"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = ">= 2.23.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = ">= 2.11.0"
    }
    null = {
      source  = "hashicorp/null"
      version = ">= 3.2.0"
    }
    time = {
      source  = "hashicorp/time"
      version = ">= 0.9.0"
    }
  }
}

provider "ibm" {
  ibmcloud_api_key = var.ibmcloud_api_key
  region           = var.region
}
```

## Step 2: Create the VPC

Look up the existing resource group, then create the VPC in it. Setting `address_prefix_management` to `manual` stops the VPC from creating address prefixes, because the next step creates the one that the subnet needs. The three default names set the names of the VPC's default network ACL, security group and routing table.

```hcl
# -----------------------------------------------------------------------------
# Data Sources
# -----------------------------------------------------------------------------
data "ibm_resource_group" "rg" {
  name = var.resource_group
}

# -----------------------------------------------------------------------------
# VPC
# -----------------------------------------------------------------------------
resource "ibm_is_vpc" "vpc" {
  name                        = var.vpc_name
  resource_group              = data.ibm_resource_group.rg.id
  address_prefix_management   = "manual"  # Disable auto-created prefixes
  default_network_acl_name    = var.acl_name
  default_security_group_name = var.sg_name
  default_routing_table_name  = var.rt_name
}
```

## Step 3: Create the address prefix and the subnet

Create the address prefix first. A subnet with a custom CIDR needs a prefix that covers it. Then create the subnet with the same CIDR (`10.240.0.0/24` by default) in the same zone. The `depends_on` line makes Terraform create the prefix first.

```hcl
# -----------------------------------------------------------------------------
# Address Prefix (required before creating subnet with custom CIDR)
# -----------------------------------------------------------------------------
resource "ibm_is_vpc_address_prefix" "addr_prefix" {
  name = var.addr_prefix_name
  vpc  = ibm_is_vpc.vpc.id
  zone = var.zone
  cidr = var.subnet_cidr
}

# -----------------------------------------------------------------------------
# Subnet with explicit CIDR
# -----------------------------------------------------------------------------
resource "ibm_is_subnet" "subnet" {
  name            = var.subnet_name
  vpc             = ibm_is_vpc.vpc.id
  zone            = var.zone
  ipv4_cidr_block = var.subnet_cidr
  resource_group  = data.ibm_resource_group.rg.id

  depends_on = [ibm_is_vpc_address_prefix.addr_prefix]
}
```

## Step 4: Create the public gateway

Create a public gateway in the zone and attach it to the subnet. The cluster workers use it for outbound access.

```hcl
# -----------------------------------------------------------------------------
# Public Gateway
# -----------------------------------------------------------------------------
resource "ibm_is_public_gateway" "pgw" {
  name           = var.pgw_name
  vpc            = ibm_is_vpc.vpc.id
  zone           = var.zone
  resource_group = data.ibm_resource_group.rg.id
}

resource "ibm_is_subnet_public_gateway_attachment" "pgw_attachment" {
  subnet         = ibm_is_subnet.subnet.id
  public_gateway = ibm_is_public_gateway.pgw.id
}
```

## Step 5: Create the Cloud Object Storage instance

The cluster needs a COS instance for the OpenShift internal registry. The instance uses the `standard` plan and the location `global`.

```hcl
# -----------------------------------------------------------------------------
# Cloud Object Storage (required for OpenShift internal registry)
# -----------------------------------------------------------------------------
resource "ibm_resource_instance" "cos" {
  name              = var.cos_name
  service           = "cloud-object-storage"
  plan              = "standard"
  location          = "global"
  resource_group_id = data.ibm_resource_group.rg.id
}
```

## Step 6: Create Key Protect, a root key and an authorization policy

Create the Key Protect instance (plan `tiered-pricing`), a root key (`standard_key = false` makes it a root key) and the authorization policy. The policy gives the `containers-kubernetes` service the `Reader` role on this instance. It is created before the cluster, so that encryption is configured when the cluster is created.

```hcl
# -----------------------------------------------------------------------------
# Key Protect (for cluster encryption)
# -----------------------------------------------------------------------------
resource "ibm_resource_instance" "kp" {
  name              = var.kp_name
  service           = "kms"
  plan              = "tiered-pricing"
  location          = var.region
  resource_group_id = data.ibm_resource_group.rg.id
}

resource "ibm_kms_key" "root_key" {
  instance_id  = ibm_resource_instance.kp.guid
  key_name     = var.kp_root_key_name
  standard_key = false  # Root key for encryption
}

# Authorization policy for OpenShift to use Key Protect (service-to-service)
# Created before cluster so encryption can be configured at cluster creation
resource "ibm_iam_authorization_policy" "kp_auth" {
  source_service_name         = "containers-kubernetes"
  target_service_name         = "kms"
  target_resource_instance_id = ibm_resource_instance.kp.guid
  roles                       = ["Reader"]
}
```

## Step 7: Create Secrets Manager and a secret group

Create the Secrets Manager instance (plan `standard`) and a secret group in it. The cluster links to this instance.

```hcl
# -----------------------------------------------------------------------------
# Secrets Manager
# -----------------------------------------------------------------------------
resource "ibm_resource_instance" "sm" {
  name              = var.sm_name
  service           = "secrets-manager"
  plan              = "standard"
  location          = var.region
  resource_group_id = data.ibm_resource_group.rg.id
}

resource "ibm_sm_secret_group" "secret_group" {
  instance_id = ibm_resource_instance.sm.guid
  name        = var.sm_secret_group
  description = "Secret group for OpenShift Virtualization cluster"
}
```

## Step 8: Create the Logs and Monitoring instances

Create the IBM Cloud Logs instance and the IBM Cloud Monitoring instance. The Monitoring instance uses the service name `sysdig-monitor` and the plan `graduated-tier`.

```hcl
# -----------------------------------------------------------------------------
# Logging (IBM Cloud Logs)
# -----------------------------------------------------------------------------
resource "ibm_resource_instance" "logging" {
  name              = var.logging_name
  service           = "logs"
  plan              = "standard"
  location          = var.region
  resource_group_id = data.ibm_resource_group.rg.id
}

# -----------------------------------------------------------------------------
# Monitoring (IBM Cloud Monitoring)
# -----------------------------------------------------------------------------
resource "ibm_resource_instance" "monitoring" {
  name              = var.monitoring_name
  service           = "sysdig-monitor"
  plan              = "graduated-tier"
  location          = var.region
  resource_group_id = data.ibm_resource_group.rg.id
}
```

## Next steps

Continue with [Create the ROKS-V cluster and ODF with Terraform](06-create-the-roks-v-cluster-and-odf-with-terraform.md).

## Where these come from

- [Terraform IBM provider](https://registry.terraform.io/providers/IBM-Cloud/ibm/latest/docs)
- [IBM Cloud cluster encryption](https://cloud.ibm.com/docs/openshift?topic=openshift-encryption)
- [IBM Key Protect](https://cloud.ibm.com/catalog/services/key-protect)
