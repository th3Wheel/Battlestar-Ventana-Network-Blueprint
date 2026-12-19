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
  virtual_machines = {}
  containers       = {}
}

run "fixtures" {
  module {
    source = "./tests/fixtures"
  }
}

run "valid_fixtures_and_boundary_values_pass" {
  command = plan

  variables {
    virtual_machines = {
      app-vm-01 = run.fixtures.vm
      edge-vm-01 = merge(run.fixtures.vm, {
        vm_id = 100
        network = [
          merge(run.fixtures.vm.network[0], { vlan_id = 1 }),
          merge(run.fixtures.vm.network[0], { vlan_id = 4094 }),
        ]
      })
    }
    containers = {
      app-ct-01 = run.fixtures.container
      edge-ct-01 = merge(run.fixtures.container, {
        vm_id      = 999999999
        memory_mib = 64
        swap_mib   = 0
        network = concat(
          [{ bridge = "vmbr0", mac_address = run.fixtures.macs.valid }],
          [for i in range(9) : { bridge = "vmbr0" }],
        )
      })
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
    virtual_machines = { App-VM-01 = run.fixtures.vm }
  }

  expect_failures = [var.virtual_machines]
}

run "vm_on_undeclared_node_is_rejected" {
  command = plan

  variables {
    virtual_machines = { app-vm-01 = merge(run.fixtures.vm, { node_name = "pve-node-03" }) }
  }

  expect_failures = [var.virtual_machines]
}

run "vm_id_below_100_is_rejected" {
  command = plan

  variables {
    virtual_machines = { app-vm-01 = merge(run.fixtures.vm, { vm_id = 99 }) }
  }

  expect_failures = [var.virtual_machines]
}

run "fractional_vm_id_is_rejected" {
  command = plan

  variables {
    virtual_machines = { app-vm-01 = merge(run.fixtures.vm, { vm_id = 4101.5 }) }
  }

  expect_failures = [var.virtual_machines]
}

run "vm_without_cores_is_rejected" {
  command = plan

  variables {
    virtual_machines = { app-vm-01 = merge(run.fixtures.vm, { cpu = { cores = 0 } }) }
  }

  expect_failures = [var.virtual_machines]
}

run "vm_with_too_little_memory_is_rejected" {
  command = plan

  variables {
    virtual_machines = { app-vm-01 = merge(run.fixtures.vm, { memory_mib = 128 }) }
  }

  expect_failures = [var.virtual_machines]
}

run "unknown_bios_is_rejected" {
  command = plan

  variables {
    virtual_machines = { app-vm-01 = merge(run.fixtures.vm, { bios = "uefi" }) }
  }

  expect_failures = [var.virtual_machines]
}

run "ide_disk_is_rejected" {
  command = plan

  variables {
    virtual_machines = { app-vm-01 = merge(run.fixtures.vm, { disks = [merge(run.fixtures.vm.disks[0], { interface = "ide0" })] }) }
  }

  expect_failures = [var.virtual_machines]
}

run "zero_size_disk_is_rejected" {
  command = plan

  variables {
    virtual_machines = { app-vm-01 = merge(run.fixtures.vm, { disks = [merge(run.fixtures.vm.disks[0], { size_gib = 0 })] }) }
  }

  expect_failures = [var.virtual_machines]
}

run "repeated_disk_interface_is_rejected" {
  command = plan

  variables {
    virtual_machines = { app-vm-01 = merge(run.fixtures.vm, { disks = concat(run.fixtures.vm.disks, [merge(run.fixtures.vm.disks[0], { size_gib = 64 })]) }) }
  }

  expect_failures = [var.virtual_machines]
}

run "vm_vlan_4095_is_rejected" {
  command = plan

  variables {
    virtual_machines = { app-vm-01 = merge(run.fixtures.vm, { network = [merge(run.fixtures.vm.network[0], { vlan_id = 4095 })] }) }
  }

  expect_failures = [var.virtual_machines]
}

run "vm_vlan_0_is_rejected" {
  command = plan

  variables {
    virtual_machines = { app-vm-01 = merge(run.fixtures.vm, { network = [merge(run.fixtures.vm.network[0], { vlan_id = 0 })] }) }
  }

  expect_failures = [var.virtual_machines]
}

run "vm_lower_case_mac_is_rejected" {
  command = plan

  variables {
    virtual_machines = { app-vm-01 = merge(run.fixtures.vm, { network = [merge(run.fixtures.vm.network[0], { mac_address = run.fixtures.macs.lower_case })] }) }
  }

  expect_failures = [var.virtual_machines]
}

run "vm_multicast_mac_is_rejected" {
  command = plan

  variables {
    virtual_machines = { app-vm-01 = merge(run.fixtures.vm, { network = [merge(run.fixtures.vm.network[0], { mac_address = run.fixtures.macs.multicast })] }) }
  }

  expect_failures = [var.virtual_machines]
}

run "vm_address_that_is_not_cidr_is_rejected" {
  command = plan

  variables {
    virtual_machines = { app-vm-01 = merge(run.fixtures.vm, { cloud_init = merge(run.fixtures.vm.cloud_init, { ipv4 = [merge(run.fixtures.vm.cloud_init.ipv4[0], { address = "app-vm-01.example.invalid" })] }) }) }
  }

  expect_failures = [var.virtual_machines]
}

run "vm_ipv6_in_ipv4_field_is_rejected" {
  command = plan

  variables {
    virtual_machines = { app-vm-01 = merge(run.fixtures.vm, { cloud_init = merge(run.fixtures.vm.cloud_init, { ipv4 = [merge(run.fixtures.vm.cloud_init.ipv4[0], { address = "2001:db8::10/64" })] }) }) }
  }

  expect_failures = [var.virtual_machines]
}

run "vm_bad_gateway_is_rejected" {
  command = plan

  variables {
    virtual_machines = { app-vm-01 = merge(run.fixtures.vm, { cloud_init = merge(run.fixtures.vm.cloud_init, { ipv4 = [merge(run.fixtures.vm.cloud_init.ipv4[0], { gateway = "gateway.example.invalid" })] }) }) }
  }

  expect_failures = [var.virtual_machines]
}

run "vm_dhcp_with_gateway_is_rejected" {
  command = plan

  variables {
    virtual_machines = { app-vm-01 = merge(run.fixtures.vm, { cloud_init = merge(run.fixtures.vm.cloud_init, { ipv4 = [merge(run.fixtures.vm.cloud_init.ipv4[0], { address = "dhcp" })] }) }) }
  }

  expect_failures = [var.virtual_machines]
}

run "vm_upper_case_tag_is_rejected" {
  command = plan

  variables {
    virtual_machines = { app-vm-01 = merge(run.fixtures.vm, { tags = ["Services"] }) }
  }

  expect_failures = [var.virtual_machines]
}

run "container_name_with_capitals_is_rejected" {
  command = plan

  variables {
    containers = { App-CT-01 = run.fixtures.container }
  }

  expect_failures = [var.containers]
}

run "container_on_undeclared_node_is_rejected" {
  command = plan

  variables {
    containers = { app-ct-01 = merge(run.fixtures.container, { node_name = "pve-node-03" }) }
  }

  expect_failures = [var.containers]
}

run "container_vm_id_below_100_is_rejected" {
  command = plan

  variables {
    containers = { app-ct-01 = merge(run.fixtures.container, { vm_id = 99 }) }
  }

  expect_failures = [var.containers]
}

run "shared_vm_id_is_rejected" {
  command = plan

  variables {
    virtual_machines = { app-vm-01 = run.fixtures.vm }
    containers       = { app-ct-01 = merge(run.fixtures.container, { vm_id = run.fixtures.vm.vm_id }) }
  }

  expect_failures = [var.containers]
}

run "same_name_for_vm_and_container_is_rejected" {
  command = plan

  variables {
    virtual_machines = { app-vm-01 = run.fixtures.vm }
    containers       = { app-vm-01 = run.fixtures.container }
  }

  expect_failures = [var.containers]
}

run "container_without_cores_is_rejected" {
  command = plan

  variables {
    containers = { app-ct-01 = merge(run.fixtures.container, { cores = 0 }) }
  }

  expect_failures = [var.containers]
}

run "container_with_too_little_memory_is_rejected" {
  command = plan

  variables {
    containers = { app-ct-01 = merge(run.fixtures.container, { memory_mib = 32 }) }
  }

  expect_failures = [var.containers]
}

run "negative_swap_is_rejected" {
  command = plan

  variables {
    containers = { app-ct-01 = merge(run.fixtures.container, { swap_mib = -1 }) }
  }

  expect_failures = [var.containers]
}

run "zero_size_container_disk_is_rejected" {
  command = plan

  variables {
    containers = { app-ct-01 = merge(run.fixtures.container, { disk = merge(run.fixtures.container.disk, { size_gib = 0 }) }) }
  }

  expect_failures = [var.containers]
}

run "eleven_interfaces_are_rejected" {
  command = plan

  variables {
    containers = { app-ct-01 = merge(run.fixtures.container, { network = [for i in range(11) : { bridge = "vmbr0" }] }) }
  }

  expect_failures = [var.containers]
}

run "container_vlan_4095_is_rejected" {
  command = plan

  variables {
    containers = { app-ct-01 = merge(run.fixtures.container, { network = [merge(run.fixtures.container.network[0], { vlan_id = 4095 })] }) }
  }

  expect_failures = [var.containers]
}

run "container_lower_case_mac_is_rejected" {
  command = plan

  variables {
    containers = { app-ct-01 = merge(run.fixtures.container, { network = [merge(run.fixtures.container.network[0], { mac_address = run.fixtures.macs.lower_case })] }) }
  }

  expect_failures = [var.containers]
}

run "container_multicast_mac_is_rejected" {
  command = plan

  variables {
    containers = { app-ct-01 = merge(run.fixtures.container, { network = [merge(run.fixtures.container.network[0], { mac_address = run.fixtures.macs.multicast })] }) }
  }

  expect_failures = [var.containers]
}

run "container_address_without_prefix_is_rejected" {
  command = plan

  variables {
    containers = { app-ct-01 = merge(run.fixtures.container, { network = [merge(run.fixtures.container.network[0], { ipv4_address = "192.0.2.20" })] }) }
  }

  expect_failures = [var.containers]
}

run "container_ipv6_in_ipv4_field_is_rejected" {
  command = plan

  variables {
    containers = { app-ct-01 = merge(run.fixtures.container, { network = [merge(run.fixtures.container.network[0], { ipv4_address = "2001:db8::20/64" })] }) }
  }

  expect_failures = [var.containers]
}

run "container_bad_gateway_is_rejected" {
  command = plan

  variables {
    containers = { app-ct-01 = merge(run.fixtures.container, { network = [merge(run.fixtures.container.network[0], { ipv4_gateway = "gateway.example.invalid" })] }) }
  }

  expect_failures = [var.containers]
}

run "container_dhcp_with_gateway_is_rejected" {
  command = plan

  variables {
    containers = { app-ct-01 = merge(run.fixtures.container, { network = [merge(run.fixtures.container.network[0], { ipv4_address = "dhcp" })] }) }
  }

  expect_failures = [var.containers]
}

run "container_upper_case_tag_is_rejected" {
  command = plan

  variables {
    containers = { app-ct-01 = merge(run.fixtures.container, { tags = ["Services"] }) }
  }

  expect_failures = [var.containers]
}
