# =============================================================================
# Multi-Zone Red Hat OpenShift Virtualization Service (ROVS) on IBM Cloud
# VPC Layer — Cluster Creation via Console
# =============================================================================
#
# PROVIDER DECISION: The IBM Terraform provider does NOT expose an "offering"
# or equivalent argument on ibm_container_vpc_cluster that selects the managed
# "openshift-vs" ROVS offering. Research was conducted against the cached
# v1.88.3 provider schema and re-confirmed absent against v2.4.0; this module
# requires ibm-cloud/ibm >= 1.70.0 (v2.4.0 was used for local validation).
# The console is the only documented create path for ROVS clusters — the
# openshift-virtualization add-on is always-on and cannot be enabled post-create
# via Terraform. This module therefore provisions ONLY the VPC infrastructure
# required by ROVS. After applying, follow the "next_step" output to create
# the cluster in the IBM Cloud console.
#
# Reference: terraform-roksv/main.tf lines 35–108 (VPC layer patterns).
# =============================================================================

terraform {
  required_version = ">= 1.9.0"

  required_providers {
    ibm = {
      source  = "IBM-Cloud/ibm"
      version = ">= 1.70.0"
    }
  }
}

provider "ibm" {
  ibmcloud_api_key = var.ibmcloud_api_key
  region           = var.region
}

# -----------------------------------------------------------------------------
# Resource Group (existing)
# -----------------------------------------------------------------------------
data "ibm_resource_group" "rg" {
  name = var.resource_group_name
}

# -----------------------------------------------------------------------------
# VPC
# -----------------------------------------------------------------------------
resource "ibm_is_vpc" "vpc" {
  name                        = "${var.name_prefix}-vpc"
  resource_group              = data.ibm_resource_group.rg.id
  address_prefix_management   = "manual"
  default_network_acl_name    = "${var.name_prefix}-acl"
  default_security_group_name = "${var.name_prefix}-sg"
  default_routing_table_name  = "${var.name_prefix}-rt"
}

# -----------------------------------------------------------------------------
# Address Prefixes (one per zone)
# -----------------------------------------------------------------------------
resource "ibm_is_vpc_address_prefix" "prefix" {
  for_each = var.subnet_cidrs

  name = "${var.name_prefix}-prefix-${each.key}"
  vpc  = ibm_is_vpc.vpc.id
  zone = each.key
  cidr = each.value
}

# -----------------------------------------------------------------------------
# Subnets (one per zone, explicit CIDR)
# -----------------------------------------------------------------------------
resource "ibm_is_subnet" "subnet" {
  for_each = var.subnet_cidrs

  name            = "${var.name_prefix}-subnet-${each.key}"
  vpc             = ibm_is_vpc.vpc.id
  zone            = each.key
  ipv4_cidr_block = each.value
  resource_group  = data.ibm_resource_group.rg.id

  depends_on = [ibm_is_vpc_address_prefix.prefix]
}

# -----------------------------------------------------------------------------
# Public Gateways (one per zone) + Subnet Attachments
# -----------------------------------------------------------------------------
resource "ibm_is_public_gateway" "pgw" {
  for_each = var.subnet_cidrs

  name           = "${var.name_prefix}-pgw-${each.key}"
  vpc            = ibm_is_vpc.vpc.id
  zone           = each.key
  resource_group = data.ibm_resource_group.rg.id
}

resource "ibm_is_subnet_public_gateway_attachment" "pgw_attachment" {
  for_each = var.subnet_cidrs

  subnet         = ibm_is_subnet.subnet[each.key].id
  public_gateway = ibm_is_public_gateway.pgw[each.key].id
}
