mock_provider "proxmox" {
  mock_data "proxmox_virtual_environment_nodes" {
    defaults = {
      names  = ["pve-node-01", "pve-node-02"]
      online = [true, true]
    }
  }
}

variables {
  proxmox_endpoint = "https://pve.example.invalid:8006/"
  state_passphrase = "test-only-passphrase-not-a-secret"
  nodes            = ["pve-node-01", "pve-node-02"]

  virtual_machines = {
    app-vm-01 = {
      node_name  = "pve-node-02"
      vm_id      = 4101
      tags       = ["services"]
      cpu        = { cores = 2 }
      memory_mib = 4096
      disks      = [{ interface = "scsi0", datastore_id = "local-lvm", size_gib = 32 }]
      network    = [{ bridge = "vmbr0", vlan_id = 20 }]
      cloud_init = {
        datastore_id = "local-lvm"
        ipv4         = [{ address = "192.0.2.10/24", gateway = "192.0.2.1" }]
      }
    }
  }

  containers = {
    app-ct-01 = {
      node_name        = "pve-node-02"
      vm_id            = 4201
      template_file_id = "local:vztmpl/example-template.tar.zst"
      cores            = 1
      memory_mib       = 512
      disk             = { datastore_id = "local-lvm", size_gib = 8 }
      network          = [{ bridge = "vmbr0", vlan_id = 30 }]
    }
  }
}

run "guests_are_planned_with_their_settings" {
  command = plan

  assert {
    condition     = proxmox_virtual_environment_vm.this["app-vm-01"].name == "app-vm-01"
    error_message = "The map key should become the virtual machine's name."
  }

  assert {
    condition     = proxmox_virtual_environment_vm.this["app-vm-01"].tags == tolist(["opentofu", "services"])
    error_message = "Tags should be sorted and always include opentofu."
  }

  assert {
    condition     = proxmox_virtual_environment_vm.this["app-vm-01"].network_device[0].vlan_id == 20
    error_message = "The VLAN tag should reach the network device."
  }

  assert {
    condition     = proxmox_virtual_environment_container.this["app-ct-01"].initialization[0].hostname == "app-ct-01"
    error_message = "The map key should become the container's host name."
  }

  assert {
    condition     = proxmox_virtual_environment_container.this["app-ct-01"].network_interface[0].name == "eth0"
    error_message = "Container interfaces should be named eth0 upward."
  }

  assert {
    condition     = proxmox_virtual_environment_container.this["app-ct-01"].initialization[0].ip_config[0].ipv4[0].address == "dhcp"
    error_message = "A container interface without an address should use DHCP."
  }

  assert {
    condition     = proxmox_virtual_environment_container.this["app-ct-01"].unprivileged
    error_message = "Containers should be unprivileged by default."
  }
}

run "no_guests_is_valid" {
  command = plan

  variables {
    virtual_machines = {}
    containers       = {}
  }

  assert {
    condition     = length(proxmox_virtual_environment_vm.this) == 0 && length(proxmox_virtual_environment_container.this) == 0
    error_message = "Empty maps should plan no guests."
  }
}

run "upper_case_mac_is_passed_through" {
  command = plan

  variables {
    containers = {
      app-ct-01 = {
        node_name        = "pve-node-02"
        vm_id            = 4201
        template_file_id = "local:vztmpl/example-template.tar.zst"
        cores            = 1
        memory_mib       = 512
        disk             = { datastore_id = "local-lvm", size_gib = 8 }
        network          = [{ bridge = "vmbr0", mac_address = join(":", ["02", "00", "00", "00", "00", "0A"]) }]
      }
    }
  }

  assert {
    condition     = proxmox_virtual_environment_container.this["app-ct-01"].network_interface[0].mac_address == join(":", ["02", "00", "00", "00", "00", "0A"])
    error_message = "A pinned MAC address should reach the container's interface."
  }
}

run "guest_on_undeclared_node_is_rejected" {
  command = plan

  variables {
    containers = {
      app-ct-01 = {
        node_name        = "pve-node-03"
        vm_id            = 4201
        template_file_id = "local:vztmpl/example-template.tar.zst"
        cores            = 1
        memory_mib       = 512
        disk             = { datastore_id = "local-lvm", size_gib = 8 }
      }
    }
  }

  expect_failures = [var.containers]
}

run "shared_vm_id_is_rejected" {
  command = plan

  variables {
    containers = {
      app-ct-01 = {
        node_name        = "pve-node-02"
        vm_id            = 4101
        template_file_id = "local:vztmpl/example-template.tar.zst"
        cores            = 1
        memory_mib       = 512
        disk             = { datastore_id = "local-lvm", size_gib = 8 }
      }
    }
  }

  expect_failures = [var.containers]
}

run "lower_case_mac_is_rejected" {
  command = plan

  variables {
    virtual_machines = {
      app-vm-01 = {
        node_name  = "pve-node-02"
        vm_id      = 4101
        cpu        = { cores = 2 }
        memory_mib = 4096
        disks      = [{ interface = "scsi0", datastore_id = "local-lvm", size_gib = 32 }]
        network    = [{ bridge = "vmbr0", mac_address = join(":", ["02", "00", "00", "00", "00", "0a"]) }]
      }
    }
  }

  expect_failures = [var.virtual_machines]
}

run "out_of_range_vlan_is_rejected" {
  command = plan

  variables {
    virtual_machines = {
      app-vm-01 = {
        node_name  = "pve-node-02"
        vm_id      = 4101
        cpu        = { cores = 2 }
        memory_mib = 4096
        disks      = [{ interface = "scsi0", datastore_id = "local-lvm", size_gib = 32 }]
        network    = [{ bridge = "vmbr0", vlan_id = 4095 }]
      }
    }
  }

  expect_failures = [var.virtual_machines]
}

run "address_without_prefix_is_rejected" {
  command = plan

  variables {
    containers = {
      app-ct-01 = {
        node_name        = "pve-node-02"
        vm_id            = 4201
        template_file_id = "local:vztmpl/example-template.tar.zst"
        cores            = 1
        memory_mib       = 512
        disk             = { datastore_id = "local-lvm", size_gib = 8 }
        network          = [{ bridge = "vmbr0", ipv4_address = "192.0.2.20" }]
      }
    }
  }

  expect_failures = [var.containers]
}

run "repeated_disk_interface_is_rejected" {
  command = plan

  variables {
    virtual_machines = {
      app-vm-01 = {
        node_name  = "pve-node-02"
        vm_id      = 4101
        cpu        = { cores = 2 }
        memory_mib = 4096
        disks = [
          { interface = "scsi0", datastore_id = "local-lvm", size_gib = 32 },
          { interface = "scsi0", datastore_id = "local-lvm", size_gib = 64 },
        ]
      }
    }
  }

  expect_failures = [var.virtual_machines]
}

run "upper_case_tag_is_rejected" {
  command = plan

  variables {
    virtual_machines = {
      app-vm-01 = {
        node_name  = "pve-node-02"
        vm_id      = 4101
        tags       = ["Services"]
        cpu        = { cores = 2 }
        memory_mib = 4096
        disks      = [{ interface = "scsi0", datastore_id = "local-lvm", size_gib = 32 }]
      }
    }
  }

  expect_failures = [var.virtual_machines]
}

run "same_name_for_vm_and_container_is_rejected" {
  command = plan

  variables {
    containers = {
      app-vm-01 = {
        node_name        = "pve-node-02"
        vm_id            = 4201
        template_file_id = "local:vztmpl/example-template.tar.zst"
        cores            = 1
        memory_mib       = 512
        disk             = { datastore_id = "local-lvm", size_gib = 8 }
      }
    }
  }

  expect_failures = [var.containers]
}

run "vm_address_that_is_not_cidr_is_rejected" {
  command = plan

  variables {
    virtual_machines = {
      app-vm-01 = {
        node_name  = "pve-node-02"
        vm_id      = 4101
        cpu        = { cores = 2 }
        memory_mib = 4096
        disks      = [{ interface = "scsi0", datastore_id = "local-lvm", size_gib = 32 }]
        cloud_init = {
          datastore_id = "local-lvm"
          ipv4         = [{ address = "app-vm-01.example.invalid" }]
        }
      }
    }
  }

  expect_failures = [var.virtual_machines]
}
