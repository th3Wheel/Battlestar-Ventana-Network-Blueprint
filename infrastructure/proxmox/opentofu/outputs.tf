output "cluster_nodes" {
  description = "Node names the Proxmox VE cluster reports."
  value       = sort(tolist(local.cluster_nodes))
}

output "missing_nodes" {
  description = "Declared nodes that the cluster does not report. Empty once every node, including a newly added one, has joined."
  value       = sort(tolist(setsubtract(var.nodes, local.cluster_nodes)))
}

output "virtual_machine_ids" {
  description = "vm_id of each managed virtual machine, by guest name."
  value       = { for name, vm in proxmox_virtual_environment_vm.this : name => vm.vm_id }
}

output "container_ids" {
  description = "vm_id of each managed container, by host name."
  value       = { for name, ct in proxmox_virtual_environment_container.this : name => ct.vm_id }
}
