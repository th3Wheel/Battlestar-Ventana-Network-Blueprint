data "proxmox_virtual_environment_nodes" "cluster" {}

locals {
  cluster_nodes = toset(data.proxmox_virtual_environment_nodes.cluster.names)
  online_nodes = toset([
    for index, name in data.proxmox_virtual_environment_nodes.cluster.names : name
    if data.proxmox_virtual_environment_nodes.cluster.online[index]
  ])
}

check "declared_nodes_joined_cluster" {
  assert {
    condition     = length(setsubtract(var.nodes, local.cluster_nodes)) == 0
    error_message = "These declared nodes are not members of the cluster yet: ${join(", ", sort(setsubtract(var.nodes, local.cluster_nodes)))}."
  }
}

check "declared_nodes_online" {
  assert {
    condition     = length(setsubtract(var.nodes, local.online_nodes)) == 0
    error_message = "These declared nodes are offline or unreachable: ${join(", ", sort(setsubtract(var.nodes, local.online_nodes)))}."
  }
}
