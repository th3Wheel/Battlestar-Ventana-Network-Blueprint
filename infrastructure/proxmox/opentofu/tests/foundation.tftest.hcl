mock_provider "proxmox" {
  mock_data "proxmox_virtual_environment_nodes" {
    defaults = {
      names  = ["pve-node-01", "pve-node-02", "pve-node-04"]
      online = [true, true, false]
    }
  }
}

variables {
  proxmox_endpoint = "https://pve.example.invalid:8006/"
  state_passphrase = "test-only-passphrase-not-a-secret"
  nodes            = ["pve-node-01", "pve-node-02"]
}

run "joined_nodes_pass_both_checks" {
  command = plan

  assert {
    condition     = length(output.missing_nodes) == 0
    error_message = "No declared node should be reported missing."
  }

  assert {
    condition     = output.cluster_nodes == tolist(["pve-node-01", "pve-node-02", "pve-node-04"])
    error_message = "cluster_nodes should list every node the cluster reports, sorted."
  }
}

run "node_not_yet_joined_is_reported" {
  command = plan

  variables {
    nodes = ["pve-node-01", "pve-node-03"]
  }

  expect_failures = [check.declared_nodes_joined_cluster, check.declared_nodes_online]

  assert {
    condition     = output.missing_nodes == tolist(["pve-node-03"])
    error_message = "A node that has not joined the cluster should be listed as missing."
  }
}

run "offline_node_fails_online_check" {
  command = plan

  variables {
    nodes = ["pve-node-04"]
  }

  expect_failures = [check.declared_nodes_online]
}

run "endpoint_must_be_https" {
  command = plan

  variables {
    proxmox_endpoint = "http://pve.example.invalid:8006/"
  }

  expect_failures = [var.proxmox_endpoint]
}

run "endpoint_rejects_a_path" {
  command = plan

  variables {
    proxmox_endpoint = "https://pve.example.invalid:8006/api2/json"
  }

  expect_failures = [var.proxmox_endpoint]
}

run "short_passphrase_is_rejected" {
  command = plan

  variables {
    state_passphrase = "too-short"
  }

  expect_failures = [var.state_passphrase]
}

run "empty_node_list_is_rejected" {
  command = plan

  variables {
    nodes = []
  }

  expect_failures = [var.nodes]
}

run "invalid_node_name_is_rejected" {
  command = plan

  variables {
    nodes = ["-bad-name"]
  }

  expect_failures = [var.nodes]
}

run "fixtures" {
  module {
    source = "./tests/fixtures"
  }
}

run "vm_on_offline_node_is_refused" {
  command = plan

  variables {
    nodes            = ["pve-node-01", "pve-node-04"]
    virtual_machines = { app-vm-01 = merge(run.fixtures.vm, { node_name = "pve-node-04" }) }
  }

  expect_failures = [check.declared_nodes_online, proxmox_virtual_environment_vm.this]
}

run "container_on_node_not_yet_joined_is_refused" {
  command = plan

  variables {
    nodes      = ["pve-node-01", "pve-node-03"]
    containers = { app-ct-01 = merge(run.fixtures.container, { node_name = "pve-node-03" }) }
  }

  expect_failures = [check.declared_nodes_joined_cluster, check.declared_nodes_online, proxmox_virtual_environment_container.this]
}
