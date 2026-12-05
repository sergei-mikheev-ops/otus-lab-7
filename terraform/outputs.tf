locals {
  cp      = [for k, v in var.nodes : k if v.role == "control"]
  workers = [for k, v in var.nodes : k if v.role == "worker"]
}

output "inventory_yaml" {
  value = yamlencode({
    all = {
      hosts = { for k, v in var.nodes : k => { ansible_host = v.ip, ip = v.ip, access_ip = v.ip } }
      children = {
        kube_control_plane = { hosts = { for k in local.cp : k => {} } }
        kube_node          = { hosts = { for k in local.workers : k => {} } }
        etcd               = { hosts = { for k in local.cp : k => {} } }
        k8s_cluster        = { children = { kube_control_plane = {}, kube_node = {} } }
      }
    }
  })
}
