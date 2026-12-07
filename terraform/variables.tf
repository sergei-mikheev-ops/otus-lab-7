variable "pve_endpoint" {
  type = string
}

variable "pve_token_id" {
  type = string
}

variable "pve_token_secret" {
  type      = string
  sensitive = true
}

variable "ssh_public_key" {
  type = string
}

variable "template_id" {
  default = 9000
}

variable "template_node" {
  default = "dc-pve-01"
}

variable "pool_id" {
  default = "workload"
}

variable "bridge" {
  default = "vmbr0"
}

variable "gateway" {
  default = "192.168.102.1"
}

variable "dns_servers" {
  default = ["192.168.102.1"]
}

variable "nodes" {
  type = map(object({
    role         = string
    pve_node     = string
    vm_id        = number
    ip           = string
    cores        = number
    memory       = number
    disk_gb      = number
    data_disk_gb = number # второй raw-диск под OSD Rook (0 = без диска данных)
  }))
  default = {
    k8s-cp-1 = { role = "control", pve_node = "dc-pve-01", vm_id = 9401, ip = "192.168.102.10", cores = 2, memory = 4096, disk_gb = 30, data_disk_gb = 0 }
    k8s-w-1  = { role = "worker", pve_node = "dc-pve-02", vm_id = 9402, ip = "192.168.102.11", cores = 4, memory = 8192, disk_gb = 30, data_disk_gb = 20 }
    k8s-w-2  = { role = "worker", pve_node = "dc-pve-03", vm_id = 9403, ip = "192.168.102.12", cores = 4, memory = 8192, disk_gb = 30, data_disk_gb = 20 }
    k8s-w-3  = { role = "worker", pve_node = "dc-pve-01", vm_id = 9404, ip = "192.168.102.13", cores = 4, memory = 8192, disk_gb = 30, data_disk_gb = 20 }
  }
}
