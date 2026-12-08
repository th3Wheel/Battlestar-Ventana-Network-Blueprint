output "cluster_nodes" {
  description = "Node names the Proxmox VE cluster reports."
  value       = sort(tolist(local.cluster_nodes))
}

output "missing_nodes" {
  description = "Declared nodes that the cluster does not report. Empty once every node, including a newly added one, has joined."
  value       = sort(tolist(setsubtract(var.nodes, local.cluster_nodes)))
}
