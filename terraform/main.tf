terraform {
  required_version = "~> 1.12.2"
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "0.116.0"
    }
  }
  backend "http" {} # адрес и lock задаются через TF_HTTP_* в pipeline
}

provider "proxmox" {
  endpoint  = var.pve_endpoint
  api_token = "${var.pve_token_id}=${var.pve_token_secret}"
  insecure  = true # самоподписанный сертификат PVE (лаборатория)
}
