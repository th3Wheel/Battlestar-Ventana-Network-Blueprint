resource "proxmox_virtual_environment_container" "this" {
  for_each = var.containers

  node_name     = each.value.node_name
  vm_id         = each.value.vm_id
  description   = each.value.description
  tags          = sort(distinct(concat(["opentofu"], each.value.tags)))
  started       = each.value.started
  start_on_boot = each.value.start_on_boot
  protection    = each.value.protection
  unprivileged  = each.value.unprivileged
  migrate       = true

  operating_system {
    template_file_id = each.value.template_file_id
    type             = each.value.os_type
  }

  cpu {
    cores = each.value.cores
  }

  memory {
    dedicated = each.value.memory_mib
    swap      = each.value.swap_mib
  }

  disk {
    datastore_id = each.value.disk.datastore_id
    size         = each.value.disk.size_gib
  }

  features {
    nesting = each.value.nesting
  }

  dynamic "network_interface" {
    for_each = each.value.network
    content {
      name        = "eth${network_interface.key}"
      bridge      = network_interface.value.bridge
      vlan_id     = network_interface.value.vlan_id
      mac_address = network_interface.value.mac_address
      firewall    = network_interface.value.firewall
    }
  }

  initialization {
    hostname = each.key

    dynamic "ip_config" {
      for_each = each.value.network
      content {
        ipv4 {
          address = ip_config.value.ipv4_address
          gateway = ip_config.value.ipv4_gateway
        }
      }
    }

    dynamic "dns" {
      for_each = each.value.dns_domain == null && length(each.value.dns_servers) == 0 ? [] : [true]
      content {
        domain  = each.value.dns_domain
        servers = each.value.dns_servers
      }
    }

    dynamic "user_account" {
      for_each = length(each.value.ssh_public_keys) == 0 ? [] : [each.value.ssh_public_keys]
      content {
        keys = user_account.value
      }
    }
  }

  lifecycle {
    precondition {
      condition     = contains(local.online_nodes, each.value.node_name)
      error_message = "The container ${each.key} is placed on ${each.value.node_name}, which has not joined the cluster or is offline."
    }
  }
}
