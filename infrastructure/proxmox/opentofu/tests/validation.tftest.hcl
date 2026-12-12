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
}

run "valid_fixtures_and_boundary_values_pass" {
  command = plan

  variables {
    virtual_machines = {
      app-vm-01 = {
        node_name = "pve-node-02"
        vm_id     = 4101
        cpu = {
          cores = 2
        }
        memory_mib = 4096
        disks = [
          {
            interface    = "scsi0"
            datastore_id = "local-lvm"
            size_gib     = 32
          },
        ]
        network = [
          {
            bridge  = "vmbr0"
            vlan_id = 20
          },
        ]
        cloud_init = {
          datastore_id = "local-lvm"
          ipv4 = [
            {
              address = "192.0.2.10/24"
              gateway = "192.0.2.1"
            },
          ]
          username = "admin"
          ssh_public_keys = [
            "ssh-ed25519 AAAA-placeholder user@example.invalid",
          ]
        }
      }
      edge-vm-01 = {
        node_name = "pve-node-02"
        vm_id     = 100
        cpu = {
          cores = 2
        }
        memory_mib = 4096
        disks = [
          {
            interface    = "scsi0"
            datastore_id = "local-lvm"
            size_gib     = 32
          },
        ]
        network = [
          {
            bridge  = "vmbr0"
            vlan_id = 1
          },
          {
            bridge  = "vmbr0"
            vlan_id = 4094
          },
        ]
        cloud_init = {
          datastore_id = "local-lvm"
          ipv4 = [
            {
              address = "192.0.2.10/24"
              gateway = "192.0.2.1"
            },
          ]
          username = "admin"
          ssh_public_keys = [
            "ssh-ed25519 AAAA-placeholder user@example.invalid",
          ]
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
        disk = {
          datastore_id = "local-lvm"
          size_gib     = 8
        }
        network = [
          {
            bridge       = "vmbr0"
            vlan_id      = 30
            ipv4_address = "192.0.2.20/24"
            ipv4_gateway = "192.0.2.1"
          },
        ]
      }
      edge-ct-01 = {
        node_name        = "pve-node-02"
        vm_id            = 999999999
        template_file_id = "local:vztmpl/example-template.tar.zst"
        cores            = 1
        memory_mib       = 64
        disk = {
          datastore_id = "local-lvm"
          size_gib     = 8
        }
        network = [
          {
            bridge      = "vmbr0"
            mac_address = join(":", ["02", "00", "00", "00", "00", "0A"])
          },
          {
            bridge = "vmbr0"
          },
          {
            bridge = "vmbr0"
          },
          {
            bridge = "vmbr0"
          },
          {
            bridge = "vmbr0"
          },
          {
            bridge = "vmbr0"
          },
          {
            bridge = "vmbr0"
          },
          {
            bridge = "vmbr0"
          },
          {
            bridge = "vmbr0"
          },
          {
            bridge = "vmbr0"
          },
        ]
        swap_mib = 0
      }
    }
  }

  assert {
    condition     = length(proxmox_virtual_environment_vm.this) == 2 && length(proxmox_virtual_environment_container.this) == 2
    error_message = "The valid fixtures and the boundary values should all plan."
  }
}

run "vm_name_with_capitals_is_rejected" {
  command = plan

  variables {
    virtual_machines = {
      App-VM-01 = {
        node_name = "pve-node-02"
        vm_id     = 4101
        cpu = {
          cores = 2
        }
        memory_mib = 4096
        disks = [
          {
            interface    = "scsi0"
            datastore_id = "local-lvm"
            size_gib     = 32
          },
        ]
        network = [
          {
            bridge  = "vmbr0"
            vlan_id = 20
          },
        ]
        cloud_init = {
          datastore_id = "local-lvm"
          ipv4 = [
            {
              address = "192.0.2.10/24"
              gateway = "192.0.2.1"
            },
          ]
          username = "admin"
          ssh_public_keys = [
            "ssh-ed25519 AAAA-placeholder user@example.invalid",
          ]
        }
      }
    }
    containers = {}
  }

  expect_failures = [var.virtual_machines]
}

run "vm_on_undeclared_node_is_rejected" {
  command = plan

  variables {
    virtual_machines = {
      app-vm-01 = {
        node_name = "pve-node-03"
        vm_id     = 4101
        cpu = {
          cores = 2
        }
        memory_mib = 4096
        disks = [
          {
            interface    = "scsi0"
            datastore_id = "local-lvm"
            size_gib     = 32
          },
        ]
        network = [
          {
            bridge  = "vmbr0"
            vlan_id = 20
          },
        ]
        cloud_init = {
          datastore_id = "local-lvm"
          ipv4 = [
            {
              address = "192.0.2.10/24"
              gateway = "192.0.2.1"
            },
          ]
          username = "admin"
          ssh_public_keys = [
            "ssh-ed25519 AAAA-placeholder user@example.invalid",
          ]
        }
      }
    }
    containers = {}
  }

  expect_failures = [var.virtual_machines]
}

run "vm_id_below_100_is_rejected" {
  command = plan

  variables {
    virtual_machines = {
      app-vm-01 = {
        node_name = "pve-node-02"
        vm_id     = 99
        cpu = {
          cores = 2
        }
        memory_mib = 4096
        disks = [
          {
            interface    = "scsi0"
            datastore_id = "local-lvm"
            size_gib     = 32
          },
        ]
        network = [
          {
            bridge  = "vmbr0"
            vlan_id = 20
          },
        ]
        cloud_init = {
          datastore_id = "local-lvm"
          ipv4 = [
            {
              address = "192.0.2.10/24"
              gateway = "192.0.2.1"
            },
          ]
          username = "admin"
          ssh_public_keys = [
            "ssh-ed25519 AAAA-placeholder user@example.invalid",
          ]
        }
      }
    }
    containers = {}
  }

  expect_failures = [var.virtual_machines]
}

run "fractional_vm_id_is_rejected" {
  command = plan

  variables {
    virtual_machines = {
      app-vm-01 = {
        node_name = "pve-node-02"
        vm_id     = 4101.5
        cpu = {
          cores = 2
        }
        memory_mib = 4096
        disks = [
          {
            interface    = "scsi0"
            datastore_id = "local-lvm"
            size_gib     = 32
          },
        ]
        network = [
          {
            bridge  = "vmbr0"
            vlan_id = 20
          },
        ]
        cloud_init = {
          datastore_id = "local-lvm"
          ipv4 = [
            {
              address = "192.0.2.10/24"
              gateway = "192.0.2.1"
            },
          ]
          username = "admin"
          ssh_public_keys = [
            "ssh-ed25519 AAAA-placeholder user@example.invalid",
          ]
        }
      }
    }
    containers = {}
  }

  expect_failures = [var.virtual_machines]
}

run "vm_without_cores_is_rejected" {
  command = plan

  variables {
    virtual_machines = {
      app-vm-01 = {
        node_name = "pve-node-02"
        vm_id     = 4101
        cpu = {
          cores = 0
        }
        memory_mib = 4096
        disks = [
          {
            interface    = "scsi0"
            datastore_id = "local-lvm"
            size_gib     = 32
          },
        ]
        network = [
          {
            bridge  = "vmbr0"
            vlan_id = 20
          },
        ]
        cloud_init = {
          datastore_id = "local-lvm"
          ipv4 = [
            {
              address = "192.0.2.10/24"
              gateway = "192.0.2.1"
            },
          ]
          username = "admin"
          ssh_public_keys = [
            "ssh-ed25519 AAAA-placeholder user@example.invalid",
          ]
        }
      }
    }
    containers = {}
  }

  expect_failures = [var.virtual_machines]
}

run "vm_with_too_little_memory_is_rejected" {
  command = plan

  variables {
    virtual_machines = {
      app-vm-01 = {
        node_name = "pve-node-02"
        vm_id     = 4101
        cpu = {
          cores = 2
        }
        memory_mib = 128
        disks = [
          {
            interface    = "scsi0"
            datastore_id = "local-lvm"
            size_gib     = 32
          },
        ]
        network = [
          {
            bridge  = "vmbr0"
            vlan_id = 20
          },
        ]
        cloud_init = {
          datastore_id = "local-lvm"
          ipv4 = [
            {
              address = "192.0.2.10/24"
              gateway = "192.0.2.1"
            },
          ]
          username = "admin"
          ssh_public_keys = [
            "ssh-ed25519 AAAA-placeholder user@example.invalid",
          ]
        }
      }
    }
    containers = {}
  }

  expect_failures = [var.virtual_machines]
}

run "unknown_bios_is_rejected" {
  command = plan

  variables {
    virtual_machines = {
      app-vm-01 = {
        node_name = "pve-node-02"
        vm_id     = 4101
        cpu = {
          cores = 2
        }
        memory_mib = 4096
        disks = [
          {
            interface    = "scsi0"
            datastore_id = "local-lvm"
            size_gib     = 32
          },
        ]
        network = [
          {
            bridge  = "vmbr0"
            vlan_id = 20
          },
        ]
        cloud_init = {
          datastore_id = "local-lvm"
          ipv4 = [
            {
              address = "192.0.2.10/24"
              gateway = "192.0.2.1"
            },
          ]
          username = "admin"
          ssh_public_keys = [
            "ssh-ed25519 AAAA-placeholder user@example.invalid",
          ]
        }
        bios = "uefi"
      }
    }
    containers = {}
  }

  expect_failures = [var.virtual_machines]
}

run "ide_disk_is_rejected" {
  command = plan

  variables {
    virtual_machines = {
      app-vm-01 = {
        node_name = "pve-node-02"
        vm_id     = 4101
        cpu = {
          cores = 2
        }
        memory_mib = 4096
        disks = [
          {
            interface    = "ide0"
            datastore_id = "local-lvm"
            size_gib     = 32
          },
        ]
        network = [
          {
            bridge  = "vmbr0"
            vlan_id = 20
          },
        ]
        cloud_init = {
          datastore_id = "local-lvm"
          ipv4 = [
            {
              address = "192.0.2.10/24"
              gateway = "192.0.2.1"
            },
          ]
          username = "admin"
          ssh_public_keys = [
            "ssh-ed25519 AAAA-placeholder user@example.invalid",
          ]
        }
      }
    }
    containers = {}
  }

  expect_failures = [var.virtual_machines]
}

run "zero_size_disk_is_rejected" {
  command = plan

  variables {
    virtual_machines = {
      app-vm-01 = {
        node_name = "pve-node-02"
        vm_id     = 4101
        cpu = {
          cores = 2
        }
        memory_mib = 4096
        disks = [
          {
            interface    = "scsi0"
            datastore_id = "local-lvm"
            size_gib     = 0
          },
        ]
        network = [
          {
            bridge  = "vmbr0"
            vlan_id = 20
          },
        ]
        cloud_init = {
          datastore_id = "local-lvm"
          ipv4 = [
            {
              address = "192.0.2.10/24"
              gateway = "192.0.2.1"
            },
          ]
          username = "admin"
          ssh_public_keys = [
            "ssh-ed25519 AAAA-placeholder user@example.invalid",
          ]
        }
      }
    }
    containers = {}
  }

  expect_failures = [var.virtual_machines]
}

run "repeated_disk_interface_is_rejected" {
  command = plan

  variables {
    virtual_machines = {
      app-vm-01 = {
        node_name = "pve-node-02"
        vm_id     = 4101
        cpu = {
          cores = 2
        }
        memory_mib = 4096
        disks = [
          {
            interface    = "scsi0"
            datastore_id = "local-lvm"
            size_gib     = 32
          },
          {
            interface    = "scsi0"
            datastore_id = "local-lvm"
            size_gib     = 64
          },
        ]
        network = [
          {
            bridge  = "vmbr0"
            vlan_id = 20
          },
        ]
        cloud_init = {
          datastore_id = "local-lvm"
          ipv4 = [
            {
              address = "192.0.2.10/24"
              gateway = "192.0.2.1"
            },
          ]
          username = "admin"
          ssh_public_keys = [
            "ssh-ed25519 AAAA-placeholder user@example.invalid",
          ]
        }
      }
    }
    containers = {}
  }

  expect_failures = [var.virtual_machines]
}

run "vm_vlan_4095_is_rejected" {
  command = plan

  variables {
    virtual_machines = {
      app-vm-01 = {
        node_name = "pve-node-02"
        vm_id     = 4101
        cpu = {
          cores = 2
        }
        memory_mib = 4096
        disks = [
          {
            interface    = "scsi0"
            datastore_id = "local-lvm"
            size_gib     = 32
          },
        ]
        network = [
          {
            bridge  = "vmbr0"
            vlan_id = 4095
          },
        ]
        cloud_init = {
          datastore_id = "local-lvm"
          ipv4 = [
            {
              address = "192.0.2.10/24"
              gateway = "192.0.2.1"
            },
          ]
          username = "admin"
          ssh_public_keys = [
            "ssh-ed25519 AAAA-placeholder user@example.invalid",
          ]
        }
      }
    }
    containers = {}
  }

  expect_failures = [var.virtual_machines]
}

run "vm_vlan_0_is_rejected" {
  command = plan

  variables {
    virtual_machines = {
      app-vm-01 = {
        node_name = "pve-node-02"
        vm_id     = 4101
        cpu = {
          cores = 2
        }
        memory_mib = 4096
        disks = [
          {
            interface    = "scsi0"
            datastore_id = "local-lvm"
            size_gib     = 32
          },
        ]
        network = [
          {
            bridge  = "vmbr0"
            vlan_id = 0
          },
        ]
        cloud_init = {
          datastore_id = "local-lvm"
          ipv4 = [
            {
              address = "192.0.2.10/24"
              gateway = "192.0.2.1"
            },
          ]
          username = "admin"
          ssh_public_keys = [
            "ssh-ed25519 AAAA-placeholder user@example.invalid",
          ]
        }
      }
    }
    containers = {}
  }

  expect_failures = [var.virtual_machines]
}

run "vm_lower_case_mac_is_rejected" {
  command = plan

  variables {
    virtual_machines = {
      app-vm-01 = {
        node_name = "pve-node-02"
        vm_id     = 4101
        cpu = {
          cores = 2
        }
        memory_mib = 4096
        disks = [
          {
            interface    = "scsi0"
            datastore_id = "local-lvm"
            size_gib     = 32
          },
        ]
        network = [
          {
            bridge      = "vmbr0"
            vlan_id     = 20
            mac_address = join(":", ["02", "00", "00", "00", "00", "0a"])
          },
        ]
        cloud_init = {
          datastore_id = "local-lvm"
          ipv4 = [
            {
              address = "192.0.2.10/24"
              gateway = "192.0.2.1"
            },
          ]
          username = "admin"
          ssh_public_keys = [
            "ssh-ed25519 AAAA-placeholder user@example.invalid",
          ]
        }
      }
    }
    containers = {}
  }

  expect_failures = [var.virtual_machines]
}

run "vm_multicast_mac_is_rejected" {
  command = plan

  variables {
    virtual_machines = {
      app-vm-01 = {
        node_name = "pve-node-02"
        vm_id     = 4101
        cpu = {
          cores = 2
        }
        memory_mib = 4096
        disks = [
          {
            interface    = "scsi0"
            datastore_id = "local-lvm"
            size_gib     = 32
          },
        ]
        network = [
          {
            bridge      = "vmbr0"
            vlan_id     = 20
            mac_address = join(":", ["03", "00", "00", "00", "00", "0A"])
          },
        ]
        cloud_init = {
          datastore_id = "local-lvm"
          ipv4 = [
            {
              address = "192.0.2.10/24"
              gateway = "192.0.2.1"
            },
          ]
          username = "admin"
          ssh_public_keys = [
            "ssh-ed25519 AAAA-placeholder user@example.invalid",
          ]
        }
      }
    }
    containers = {}
  }

  expect_failures = [var.virtual_machines]
}

run "vm_address_that_is_not_cidr_is_rejected" {
  command = plan

  variables {
    virtual_machines = {
      app-vm-01 = {
        node_name = "pve-node-02"
        vm_id     = 4101
        cpu = {
          cores = 2
        }
        memory_mib = 4096
        disks = [
          {
            interface    = "scsi0"
            datastore_id = "local-lvm"
            size_gib     = 32
          },
        ]
        network = [
          {
            bridge  = "vmbr0"
            vlan_id = 20
          },
        ]
        cloud_init = {
          datastore_id = "local-lvm"
          ipv4 = [
            {
              address = "app-vm-01.example.invalid"
              gateway = "192.0.2.1"
            },
          ]
          username = "admin"
          ssh_public_keys = [
            "ssh-ed25519 AAAA-placeholder user@example.invalid",
          ]
        }
      }
    }
    containers = {}
  }

  expect_failures = [var.virtual_machines]
}

run "vm_ipv6_in_ipv4_field_is_rejected" {
  command = plan

  variables {
    virtual_machines = {
      app-vm-01 = {
        node_name = "pve-node-02"
        vm_id     = 4101
        cpu = {
          cores = 2
        }
        memory_mib = 4096
        disks = [
          {
            interface    = "scsi0"
            datastore_id = "local-lvm"
            size_gib     = 32
          },
        ]
        network = [
          {
            bridge  = "vmbr0"
            vlan_id = 20
          },
        ]
        cloud_init = {
          datastore_id = "local-lvm"
          ipv4 = [
            {
              address = "2001:db8::10/64"
              gateway = "192.0.2.1"
            },
          ]
          username = "admin"
          ssh_public_keys = [
            "ssh-ed25519 AAAA-placeholder user@example.invalid",
          ]
        }
      }
    }
    containers = {}
  }

  expect_failures = [var.virtual_machines]
}

run "vm_bad_gateway_is_rejected" {
  command = plan

  variables {
    virtual_machines = {
      app-vm-01 = {
        node_name = "pve-node-02"
        vm_id     = 4101
        cpu = {
          cores = 2
        }
        memory_mib = 4096
        disks = [
          {
            interface    = "scsi0"
            datastore_id = "local-lvm"
            size_gib     = 32
          },
        ]
        network = [
          {
            bridge  = "vmbr0"
            vlan_id = 20
          },
        ]
        cloud_init = {
          datastore_id = "local-lvm"
          ipv4 = [
            {
              address = "192.0.2.10/24"
              gateway = "gateway.example.invalid"
            },
          ]
          username = "admin"
          ssh_public_keys = [
            "ssh-ed25519 AAAA-placeholder user@example.invalid",
          ]
        }
      }
    }
    containers = {}
  }

  expect_failures = [var.virtual_machines]
}

run "vm_dhcp_with_gateway_is_rejected" {
  command = plan

  variables {
    virtual_machines = {
      app-vm-01 = {
        node_name = "pve-node-02"
        vm_id     = 4101
        cpu = {
          cores = 2
        }
        memory_mib = 4096
        disks = [
          {
            interface    = "scsi0"
            datastore_id = "local-lvm"
            size_gib     = 32
          },
        ]
        network = [
          {
            bridge  = "vmbr0"
            vlan_id = 20
          },
        ]
        cloud_init = {
          datastore_id = "local-lvm"
          ipv4 = [
            {
              address = "dhcp"
              gateway = "192.0.2.1"
            },
          ]
          username = "admin"
          ssh_public_keys = [
            "ssh-ed25519 AAAA-placeholder user@example.invalid",
          ]
        }
      }
    }
    containers = {}
  }

  expect_failures = [var.virtual_machines]
}

run "vm_upper_case_tag_is_rejected" {
  command = plan

  variables {
    virtual_machines = {
      app-vm-01 = {
        node_name = "pve-node-02"
        vm_id     = 4101
        cpu = {
          cores = 2
        }
        memory_mib = 4096
        disks = [
          {
            interface    = "scsi0"
            datastore_id = "local-lvm"
            size_gib     = 32
          },
        ]
        network = [
          {
            bridge  = "vmbr0"
            vlan_id = 20
          },
        ]
        cloud_init = {
          datastore_id = "local-lvm"
          ipv4 = [
            {
              address = "192.0.2.10/24"
              gateway = "192.0.2.1"
            },
          ]
          username = "admin"
          ssh_public_keys = [
            "ssh-ed25519 AAAA-placeholder user@example.invalid",
          ]
        }
        tags = [
          "Services",
        ]
      }
    }
    containers = {}
  }

  expect_failures = [var.virtual_machines]
}

run "container_name_with_capitals_is_rejected" {
  command = plan

  variables {
    virtual_machines = {}
    containers = {
      App-CT-01 = {
        node_name        = "pve-node-02"
        vm_id            = 4201
        template_file_id = "local:vztmpl/example-template.tar.zst"
        cores            = 1
        memory_mib       = 512
        disk = {
          datastore_id = "local-lvm"
          size_gib     = 8
        }
        network = [
          {
            bridge       = "vmbr0"
            vlan_id      = 30
            ipv4_address = "192.0.2.20/24"
            ipv4_gateway = "192.0.2.1"
          },
        ]
      }
    }
  }

  expect_failures = [var.containers]
}

run "container_on_undeclared_node_is_rejected" {
  command = plan

  variables {
    virtual_machines = {}
    containers = {
      app-ct-01 = {
        node_name        = "pve-node-03"
        vm_id            = 4201
        template_file_id = "local:vztmpl/example-template.tar.zst"
        cores            = 1
        memory_mib       = 512
        disk = {
          datastore_id = "local-lvm"
          size_gib     = 8
        }
        network = [
          {
            bridge       = "vmbr0"
            vlan_id      = 30
            ipv4_address = "192.0.2.20/24"
            ipv4_gateway = "192.0.2.1"
          },
        ]
      }
    }
  }

  expect_failures = [var.containers]
}

run "container_vm_id_below_100_is_rejected" {
  command = plan

  variables {
    virtual_machines = {}
    containers = {
      app-ct-01 = {
        node_name        = "pve-node-02"
        vm_id            = 99
        template_file_id = "local:vztmpl/example-template.tar.zst"
        cores            = 1
        memory_mib       = 512
        disk = {
          datastore_id = "local-lvm"
          size_gib     = 8
        }
        network = [
          {
            bridge       = "vmbr0"
            vlan_id      = 30
            ipv4_address = "192.0.2.20/24"
            ipv4_gateway = "192.0.2.1"
          },
        ]
      }
    }
  }

  expect_failures = [var.containers]
}

run "shared_vm_id_is_rejected" {
  command = plan

  variables {
    virtual_machines = {
      app-vm-01 = {
        node_name = "pve-node-02"
        vm_id     = 4101
        cpu = {
          cores = 2
        }
        memory_mib = 4096
        disks = [
          {
            interface    = "scsi0"
            datastore_id = "local-lvm"
            size_gib     = 32
          },
        ]
        network = [
          {
            bridge  = "vmbr0"
            vlan_id = 20
          },
        ]
        cloud_init = {
          datastore_id = "local-lvm"
          ipv4 = [
            {
              address = "192.0.2.10/24"
              gateway = "192.0.2.1"
            },
          ]
          username = "admin"
          ssh_public_keys = [
            "ssh-ed25519 AAAA-placeholder user@example.invalid",
          ]
        }
      }
    }
    containers = {
      app-ct-01 = {
        node_name        = "pve-node-02"
        vm_id            = 4101
        template_file_id = "local:vztmpl/example-template.tar.zst"
        cores            = 1
        memory_mib       = 512
        disk = {
          datastore_id = "local-lvm"
          size_gib     = 8
        }
        network = [
          {
            bridge       = "vmbr0"
            vlan_id      = 30
            ipv4_address = "192.0.2.20/24"
            ipv4_gateway = "192.0.2.1"
          },
        ]
      }
    }
  }

  expect_failures = [var.containers]
}

run "same_name_for_vm_and_container_is_rejected" {
  command = plan

  variables {
    virtual_machines = {
      app-vm-01 = {
        node_name = "pve-node-02"
        vm_id     = 4101
        cpu = {
          cores = 2
        }
        memory_mib = 4096
        disks = [
          {
            interface    = "scsi0"
            datastore_id = "local-lvm"
            size_gib     = 32
          },
        ]
        network = [
          {
            bridge  = "vmbr0"
            vlan_id = 20
          },
        ]
        cloud_init = {
          datastore_id = "local-lvm"
          ipv4 = [
            {
              address = "192.0.2.10/24"
              gateway = "192.0.2.1"
            },
          ]
          username = "admin"
          ssh_public_keys = [
            "ssh-ed25519 AAAA-placeholder user@example.invalid",
          ]
        }
      }
    }
    containers = {
      app-vm-01 = {
        node_name        = "pve-node-02"
        vm_id            = 4201
        template_file_id = "local:vztmpl/example-template.tar.zst"
        cores            = 1
        memory_mib       = 512
        disk = {
          datastore_id = "local-lvm"
          size_gib     = 8
        }
        network = [
          {
            bridge       = "vmbr0"
            vlan_id      = 30
            ipv4_address = "192.0.2.20/24"
            ipv4_gateway = "192.0.2.1"
          },
        ]
      }
    }
  }

  expect_failures = [var.containers]
}

run "container_without_cores_is_rejected" {
  command = plan

  variables {
    virtual_machines = {}
    containers = {
      app-ct-01 = {
        node_name        = "pve-node-02"
        vm_id            = 4201
        template_file_id = "local:vztmpl/example-template.tar.zst"
        cores            = 0
        memory_mib       = 512
        disk = {
          datastore_id = "local-lvm"
          size_gib     = 8
        }
        network = [
          {
            bridge       = "vmbr0"
            vlan_id      = 30
            ipv4_address = "192.0.2.20/24"
            ipv4_gateway = "192.0.2.1"
          },
        ]
      }
    }
  }

  expect_failures = [var.containers]
}

run "container_with_too_little_memory_is_rejected" {
  command = plan

  variables {
    virtual_machines = {}
    containers = {
      app-ct-01 = {
        node_name        = "pve-node-02"
        vm_id            = 4201
        template_file_id = "local:vztmpl/example-template.tar.zst"
        cores            = 1
        memory_mib       = 32
        disk = {
          datastore_id = "local-lvm"
          size_gib     = 8
        }
        network = [
          {
            bridge       = "vmbr0"
            vlan_id      = 30
            ipv4_address = "192.0.2.20/24"
            ipv4_gateway = "192.0.2.1"
          },
        ]
      }
    }
  }

  expect_failures = [var.containers]
}

run "negative_swap_is_rejected" {
  command = plan

  variables {
    virtual_machines = {}
    containers = {
      app-ct-01 = {
        node_name        = "pve-node-02"
        vm_id            = 4201
        template_file_id = "local:vztmpl/example-template.tar.zst"
        cores            = 1
        memory_mib       = 512
        disk = {
          datastore_id = "local-lvm"
          size_gib     = 8
        }
        network = [
          {
            bridge       = "vmbr0"
            vlan_id      = 30
            ipv4_address = "192.0.2.20/24"
            ipv4_gateway = "192.0.2.1"
          },
        ]
        swap_mib = -1
      }
    }
  }

  expect_failures = [var.containers]
}

run "zero_size_container_disk_is_rejected" {
  command = plan

  variables {
    virtual_machines = {}
    containers = {
      app-ct-01 = {
        node_name        = "pve-node-02"
        vm_id            = 4201
        template_file_id = "local:vztmpl/example-template.tar.zst"
        cores            = 1
        memory_mib       = 512
        disk = {
          datastore_id = "local-lvm"
          size_gib     = 0
        }
        network = [
          {
            bridge       = "vmbr0"
            vlan_id      = 30
            ipv4_address = "192.0.2.20/24"
            ipv4_gateway = "192.0.2.1"
          },
        ]
      }
    }
  }

  expect_failures = [var.containers]
}

run "eleven_interfaces_are_rejected" {
  command = plan

  variables {
    virtual_machines = {}
    containers = {
      app-ct-01 = {
        node_name        = "pve-node-02"
        vm_id            = 4201
        template_file_id = "local:vztmpl/example-template.tar.zst"
        cores            = 1
        memory_mib       = 512
        disk = {
          datastore_id = "local-lvm"
          size_gib     = 8
        }
        network = [
          {
            bridge = "vmbr0"
          },
          {
            bridge = "vmbr0"
          },
          {
            bridge = "vmbr0"
          },
          {
            bridge = "vmbr0"
          },
          {
            bridge = "vmbr0"
          },
          {
            bridge = "vmbr0"
          },
          {
            bridge = "vmbr0"
          },
          {
            bridge = "vmbr0"
          },
          {
            bridge = "vmbr0"
          },
          {
            bridge = "vmbr0"
          },
          {
            bridge = "vmbr0"
          },
        ]
      }
    }
  }

  expect_failures = [var.containers]
}

run "container_vlan_4095_is_rejected" {
  command = plan

  variables {
    virtual_machines = {}
    containers = {
      app-ct-01 = {
        node_name        = "pve-node-02"
        vm_id            = 4201
        template_file_id = "local:vztmpl/example-template.tar.zst"
        cores            = 1
        memory_mib       = 512
        disk = {
          datastore_id = "local-lvm"
          size_gib     = 8
        }
        network = [
          {
            bridge       = "vmbr0"
            vlan_id      = 4095
            ipv4_address = "192.0.2.20/24"
            ipv4_gateway = "192.0.2.1"
          },
        ]
      }
    }
  }

  expect_failures = [var.containers]
}

run "container_lower_case_mac_is_rejected" {
  command = plan

  variables {
    virtual_machines = {}
    containers = {
      app-ct-01 = {
        node_name        = "pve-node-02"
        vm_id            = 4201
        template_file_id = "local:vztmpl/example-template.tar.zst"
        cores            = 1
        memory_mib       = 512
        disk = {
          datastore_id = "local-lvm"
          size_gib     = 8
        }
        network = [
          {
            bridge       = "vmbr0"
            vlan_id      = 30
            ipv4_address = "192.0.2.20/24"
            ipv4_gateway = "192.0.2.1"
            mac_address  = join(":", ["02", "00", "00", "00", "00", "0a"])
          },
        ]
      }
    }
  }

  expect_failures = [var.containers]
}

run "container_multicast_mac_is_rejected" {
  command = plan

  variables {
    virtual_machines = {}
    containers = {
      app-ct-01 = {
        node_name        = "pve-node-02"
        vm_id            = 4201
        template_file_id = "local:vztmpl/example-template.tar.zst"
        cores            = 1
        memory_mib       = 512
        disk = {
          datastore_id = "local-lvm"
          size_gib     = 8
        }
        network = [
          {
            bridge       = "vmbr0"
            vlan_id      = 30
            ipv4_address = "192.0.2.20/24"
            ipv4_gateway = "192.0.2.1"
            mac_address  = join(":", ["03", "00", "00", "00", "00", "0A"])
          },
        ]
      }
    }
  }

  expect_failures = [var.containers]
}

run "container_address_without_prefix_is_rejected" {
  command = plan

  variables {
    virtual_machines = {}
    containers = {
      app-ct-01 = {
        node_name        = "pve-node-02"
        vm_id            = 4201
        template_file_id = "local:vztmpl/example-template.tar.zst"
        cores            = 1
        memory_mib       = 512
        disk = {
          datastore_id = "local-lvm"
          size_gib     = 8
        }
        network = [
          {
            bridge       = "vmbr0"
            vlan_id      = 30
            ipv4_address = "192.0.2.20"
            ipv4_gateway = "192.0.2.1"
          },
        ]
      }
    }
  }

  expect_failures = [var.containers]
}

run "container_ipv6_in_ipv4_field_is_rejected" {
  command = plan

  variables {
    virtual_machines = {}
    containers = {
      app-ct-01 = {
        node_name        = "pve-node-02"
        vm_id            = 4201
        template_file_id = "local:vztmpl/example-template.tar.zst"
        cores            = 1
        memory_mib       = 512
        disk = {
          datastore_id = "local-lvm"
          size_gib     = 8
        }
        network = [
          {
            bridge       = "vmbr0"
            vlan_id      = 30
            ipv4_address = "2001:db8::20/64"
            ipv4_gateway = "192.0.2.1"
          },
        ]
      }
    }
  }

  expect_failures = [var.containers]
}

run "container_bad_gateway_is_rejected" {
  command = plan

  variables {
    virtual_machines = {}
    containers = {
      app-ct-01 = {
        node_name        = "pve-node-02"
        vm_id            = 4201
        template_file_id = "local:vztmpl/example-template.tar.zst"
        cores            = 1
        memory_mib       = 512
        disk = {
          datastore_id = "local-lvm"
          size_gib     = 8
        }
        network = [
          {
            bridge       = "vmbr0"
            vlan_id      = 30
            ipv4_address = "192.0.2.20/24"
            ipv4_gateway = "gateway.example.invalid"
          },
        ]
      }
    }
  }

  expect_failures = [var.containers]
}

run "container_dhcp_with_gateway_is_rejected" {
  command = plan

  variables {
    virtual_machines = {}
    containers = {
      app-ct-01 = {
        node_name        = "pve-node-02"
        vm_id            = 4201
        template_file_id = "local:vztmpl/example-template.tar.zst"
        cores            = 1
        memory_mib       = 512
        disk = {
          datastore_id = "local-lvm"
          size_gib     = 8
        }
        network = [
          {
            bridge       = "vmbr0"
            vlan_id      = 30
            ipv4_address = "dhcp"
            ipv4_gateway = "192.0.2.1"
          },
        ]
      }
    }
  }

  expect_failures = [var.containers]
}

run "container_upper_case_tag_is_rejected" {
  command = plan

  variables {
    virtual_machines = {}
    containers = {
      app-ct-01 = {
        node_name        = "pve-node-02"
        vm_id            = 4201
        template_file_id = "local:vztmpl/example-template.tar.zst"
        cores            = 1
        memory_mib       = 512
        disk = {
          datastore_id = "local-lvm"
          size_gib     = 8
        }
        network = [
          {
            bridge       = "vmbr0"
            vlan_id      = 30
            ipv4_address = "192.0.2.20/24"
            ipv4_gateway = "192.0.2.1"
          },
        ]
        tags = [
          "Services",
        ]
      }
    }
  }

  expect_failures = [var.containers]
}
