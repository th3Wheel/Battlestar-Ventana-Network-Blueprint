mock_provider "proxmox" {
  mock_data "proxmox_virtual_environment_nodes" {
    defaults = {
      names  = ["pve-node-01", "pve-node-02", "pve-node-03", "pve-node-04"]
      online = [true, true, true, true]
    }
  }
}

variables {
  state_passphrase = "test-only-passphrase-not-a-secret"
}

run "example_values_plan_cleanly" {
  command = plan

  assert {
    condition     = length(output.missing_nodes) == 0
    error_message = "Every node in the example should be a cluster member."
  }

  assert {
    condition     = length(proxmox_virtual_environment_vm.this) > 0 && length(proxmox_virtual_environment_container.this) > 0
    error_message = "The guest example should plan at least one virtual machine and one container."
  }
}
