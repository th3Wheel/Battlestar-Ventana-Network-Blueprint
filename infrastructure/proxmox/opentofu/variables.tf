variable "proxmox_endpoint" {
  description = "HTTPS URL of the Proxmox VE API, such as https://pve.example.invalid:8006/. Set it in the private values file outside the repository."
  type        = string

  validation {
    condition     = can(regex("^https://[A-Za-z0-9.-]+(:[0-9]{1,5})?/?$", var.proxmox_endpoint))
    error_message = "proxmox_endpoint must be an https:// URL with a host name and an optional port, and no path."
  }
}

variable "proxmox_insecure" {
  description = "Skip TLS verification of the Proxmox API certificate. Leave false unless the node still uses its self-signed certificate."
  type        = bool
  default     = false
  nullable    = false
}

variable "state_passphrase" {
  description = "Passphrase that encrypts state and plan files. Supply it from 1Password through TF_VAR_state_passphrase; never write it to a file in the repository."
  type        = string
  sensitive   = true

  validation {
    condition     = length(var.state_passphrase) >= 16
    error_message = "state_passphrase must be at least 16 characters long."
  }
}

variable "nodes" {
  description = "Names of the Proxmox VE nodes OpenTofu may place guests on, exactly as the cluster reports them. Every name must be a member of the cluster."
  type        = set(string)
  nullable    = false

  validation {
    condition     = length(var.nodes) > 0
    error_message = "nodes must list at least one Proxmox VE node."
  }

  validation {
    condition     = alltrue([for name in var.nodes : can(regex("^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?$", name))])
    error_message = "Each node name must be a valid host name label: letters, digits and hyphens, 1 to 63 characters, not starting or ending with a hyphen."
  }
}
