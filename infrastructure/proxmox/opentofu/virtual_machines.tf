resource "proxmox_virtual_environment_vm" "this" {
  for_each = var.virtual_machines

  name        = each.key
  node_name   = each.value.node_name
  vm_id       = each.value.vm_id
  description = each.value.description
  tags        = sort(distinct(concat(["opentofu"], each.value.tags)))
  started     = each.value.started
  on_boot     = each.value.on_boot
  protection  = each.value.protection
  bios        = each.value.bios
  machine     = each.value.machine

  migrate       = true
  scsi_hardware = "virtio-scsi-single"

  stop_on_destroy = true

  agent {
    enabled = each.value.agent_enabled
  }

  cpu {
    cores   = each.value.cpu.cores
    sockets = each.value.cpu.sockets
    type    = each.value.cpu.type
  }

  memory {
    dedicated = each.value.memory_mib
  }

  operating_system {
    type = each.value.os_type
  }

  dynamic "clone" {
    for_each = each.value.clone_from_vm_id == null ? [] : [each.value.clone_from_vm_id]
    content {
      vm_id = clone.value
      full  = true
    }
  }

  dynamic "cdrom" {
    for_each = each.value.iso_file_id == null ? [] : [each.value.iso_file_id]
    content {
      file_id   = cdrom.value
      interface = "ide2"
    }
  }

  dynamic "disk" {
    for_each = each.value.disks
    content {
      interface    = disk.value.interface
      datastore_id = disk.value.datastore_id
      size         = disk.value.size_gib
      discard      = disk.value.discard
      iothread     = startswith(disk.value.interface, "sata") ? false : disk.value.iothread
      ssd          = startswith(disk.value.interface, "virtio") ? false : disk.value.ssd
      file_format  = disk.value.file_format
    }
  }

  dynamic "network_device" {
    for_each = each.value.network
    content {
      bridge      = network_device.value.bridge
      vlan_id     = network_device.value.vlan_id
      mac_address = network_device.value.mac_address
      model       = network_device.value.model
      firewall    = network_device.value.firewall
    }
  }

  dynamic "initialization" {
    for_each = each.value.cloud_init == null ? [] : [each.value.cloud_init]
    content {
      datastore_id = initialization.value.datastore_id
      interface    = "ide0"

      dynamic "ip_config" {
        for_each = initialization.value.ipv4
        content {
          ipv4 {
            address = ip_config.value.address
            gateway = ip_config.value.gateway
          }
        }
      }

      dynamic "dns" {
        for_each = initialization.value.dns_domain == null && length(initialization.value.dns_servers) == 0 ? [] : [true]
        content {
          domain  = initialization.value.dns_domain
          servers = initialization.value.dns_servers
        }
      }

      dynamic "user_account" {
        for_each = initialization.value.username == null && length(initialization.value.ssh_public_keys) == 0 ? [] : [true]
        content {
          username = initialization.value.username
          keys     = initialization.value.ssh_public_keys
        }
      }
    }
  }

  lifecycle {
    precondition {
      condition     = contains(local.online_nodes, each.value.node_name)
      error_message = "The virtual machine ${each.key} is placed on ${each.value.node_name}, which has not joined the cluster or is offline."
    }
  }
}
