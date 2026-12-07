resource "proxmox_virtual_environment_vm" "k8s" {
  for_each = var.nodes

  name      = each.key
  node_name = each.value.pve_node
  vm_id     = each.value.vm_id
  pool_id   = var.pool_id
  tags      = concat(["k8s"], [each.value.role])
  on_boot   = true

  clone {
    vm_id        = var.template_id
    node_name    = var.template_node
    datastore_id = "vm-pool"
    full         = true
  }

  agent {
    enabled = false # в шаблоне нет guest agent; IP статические
  }

  cpu {
    cores = each.value.cores
    type  = "x86-64-v2-AES" # современный тип PVE; qemu64 по умолчанию не поддерживает v2
  }

  reboot_after_update = true # при смене cpu провайдер сам ребутнет ВМ

  memory {
    dedicated = each.value.memory
  }

  # scsi0 — системный диск; scsi1 — raw-диск под OSD Rook (только у worker'ов).
  # Оба диска через dynamic: у cp-1 data_disk_gb=0 -> только scsi0 (без изменений).
  dynamic "disk" {
    for_each = each.value.data_disk_gb > 0 ? [
      { interface = "scsi0", size = each.value.disk_gb },
      { interface = "scsi1", size = each.value.data_disk_gb },
      ] : [
      { interface = "scsi0", size = each.value.disk_gb },
    ]
    content {
      datastore_id = "vm-pool"
      interface    = disk.value.interface
      size         = disk.value.size
      discard      = "on"
    }
  }

  network_device {
    bridge = var.bridge
  }

  initialization {
    datastore_id = "vm-pool"

    ip_config {
      ipv4 {
        address = "${each.value.ip}/24"
        gateway = var.gateway
      }
    }

    dns {
      servers = var.dns_servers
    }

    user_account {
      username = "debian"
      keys     = [var.ssh_public_key]
    }
  }

  operating_system {
    type = "l26"
  }

  lifecycle {
    ignore_changes = [initialization, clone] # идемпотентность: без пересоздания ВМ
  }
}
