# Multi-zone OpenShift and ROVS clusters

This repository holds guides, scripts and Terraform modules for running OpenShift Virtualization on IBM Cloud VPC across three zones. It covers two paths:

- **ROKS-V**, a self-managed Red Hat OpenShift on IBM Cloud cluster on bare metal workers. You install OpenShift Data Foundation (ODF), OpenShift Virtualization, the Migration Toolkit for Virtualization (MTV) and NMState yourself. Chapters cover a single zone and three zones.
- **ROVS**, the managed Red Hat OpenShift Virtualization Service on IBM Cloud. You create the cluster in the IBM Cloud console. IBM installs and manages the virtualization add-on and ODF. The chapters cover planning, checking, operating and troubleshooting a cluster.

Pages that apply to both paths cover the zone layout, the storage class for VMs, creating a VM with `virtctl` and adding or removing bare metal workers.

This is not an IBM product and is not supported by IBM or by Red Hat.

## Status

Last reviewed: 28 December 2026.

The guides were written from the IBM Cloud and Red Hat documentation and from a lab in IBM Cloud region `eu-de`. The chapters, scripts and Terraform modules have not all been run end to end since their last change. Treat the commands as a starting point and check them against a test account before you use them. Creating the resources costs money: bare metal workers are billed while they exist. Chapter 20 and chapter 40 of the ROKS-V guide, and `destroy-rovs.sh` for ROVS, remove what was created.

## Requirements

- An IBM Cloud account with permission to create VPC, Kubernetes, Transit Gateway, Key Protect, Secrets Manager and Object Storage resources, and a quota for bare metal workers.
- An IBM Cloud API key, set in your shell as `IBMCLOUD_API_KEY`. Never write it into a file in this repository.
- A second API key, from a Service ID with Reader access to the Key Protect instance, set as `KP_SERVICE_API_KEY` (`kp_service_id_api_key` for Terraform). ODF stores it in a secret that can be read inside the cluster, so it must not be your account key. `deploy-roksv.sh` creates that Key Protect instance (`ocp-virt-mz-kp`) itself, so export the key before you start and give the Service ID its access while the cluster builds. `deploy-roksv.sh` and `terraform-roksv` need it. The script stops before it creates anything if the key is not set.
- The `ibmcloud` command line with the plugins that chapter 31 of the ROKS-V guide installs, plus `oc`, `jq` and `curl`.
- Terraform 1.9 or later, for the Terraform modules.
- bash 4 or later, for the scripts. The macOS `/bin/bash` is 3.2.
- An existing resource group, for the Terraform modules. The scripts create theirs if it is missing.
- An existing Transit Gateway, for the ROKS-V path. `deploy-roksv.sh`, `destroy-roksv.sh` and the `terraform-roksv` module need its ID. Set `TGW_ID` for the scripts, or `tgw_id` in `terraform.tfvars` for Terraform.

## Read the guides

Start at `docs/index.md`. It helps you choose a path, then links to the chapters in order:

- `docs/roksv/index.md` for ROKS-V.
- `docs/rovs/index.md` for ROVS.
- `docs/common/` for the pages that both paths share.

The guides are also published at <https://www.commsology.com/guides/multi-az-cluster/>.

## Scripts and Terraform

- `deploy-roksv.sh` and `destroy-roksv.sh` create and remove a three-zone ROKS-V deployment with the IBM Cloud command line.
- `terraform-roksv/` is a Terraform module for the same three-zone design. Its storage defaults and MTV channel match the script: 8 OSDs per node and no NooBaa object storage. Copy `terraform.tfvars.example` to `terraform.tfvars` and fill in your values. To give the two API keys as `TF_VAR_ibmcloud_api_key` and `TF_VAR_kp_service_id_api_key` instead, delete their lines from the file. Then run `terraform init` and `terraform apply`. If you applied this module before 29 December 2026 and did not set these variables, set `num_of_osd = "1"`, `ignore_noobaa = false`, `disable_noobaa_lb = false` and `mtv_channel = "release-v2.7"` in `terraform.tfvars` before you apply again. Without them, the apply changes the ODF add-on settings of the running cluster, and that change has not been tested.
- `deploy-rovs.sh`, `destroy-rovs.sh` and `terraform-rovs/` prepare and remove the VPC layer for ROVS. ROVS cluster creation is console-only, so the script pauses for you to create the cluster.

Before you run a script, read the variables at its top. The resource group and name prefix are examples that you can change.

```
export IBMCLOUD_API_KEY=<your-api-key>
export TGW_ID=<your-transit-gateway-id>
export KP_SERVICE_API_KEY=<service-id-api-key>
./deploy-roksv.sh
```

## Licence

Apache License 2.0. See `LICENSE`.

## Contributions

This repository is published from a private source repository, and each publish replaces its files. Pull requests and issues are not accepted here. To contact the author, use the contact details on <https://www.commsology.com>.
