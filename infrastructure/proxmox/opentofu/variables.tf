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

variable "virtual_machines" {
  description = "QEMU virtual machines keyed by guest name. Keep real entries in the private values file outside the repository."
  type = map(object({
    node_name        = string
    vm_id            = number
    description      = optional(string)
    tags             = optional(list(string), [])
    started          = optional(bool, true)
    on_boot          = optional(bool, true)
    protection       = optional(bool, true)
    bios             = optional(string, "seabios")
    machine          = optional(string, "q35")
    os_type          = optional(string, "l26")
    agent_enabled    = optional(bool, false)
    clone_from_vm_id = optional(number)
    iso_file_id      = optional(string)
    cpu = object({
      cores   = number
      sockets = optional(number, 1)
      type    = optional(string, "x86-64-v2-AES")
    })
    memory_mib = number
    disks = list(object({
      interface    = string
      datastore_id = string
      size_gib     = number
      file_format  = optional(string)
      discard      = optional(string, "on")
      iothread     = optional(bool, true)
      ssd          = optional(bool, true)
    }))
    network = optional(list(object({
      bridge      = string
      vlan_id     = optional(number)
      mac_address = optional(string)
      model       = optional(string, "virtio")
      firewall    = optional(bool, true)
    })), [])
    cloud_init = optional(object({
      datastore_id = string
      ipv4 = list(object({
        address = string
        gateway = optional(string)
      }))
      dns_domain      = optional(string)
      dns_servers     = optional(list(string), [])
      username        = optional(string)
      ssh_public_keys = optional(list(string), [])
    }))
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for name, vm in var.virtual_machines : can(regex("^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$", name))])
    error_message = "Each virtual machine key is its guest name and must be a lower-case host name label."
  }

  validation {
    condition     = alltrue([for vm in var.virtual_machines : contains(var.nodes, vm.node_name)])
    error_message = "Every virtual machine's node_name must be one of the declared nodes."
  }

  validation {
    condition     = alltrue([for vm in var.virtual_machines : vm.vm_id >= 100 && vm.vm_id <= 999999999 && floor(vm.vm_id) == vm.vm_id])
    error_message = "vm_id must be a whole number from 100 to 999999999."
  }

  validation {
    condition     = alltrue([for vm in var.virtual_machines : vm.cpu.cores >= 1 && vm.cpu.sockets >= 1 && vm.memory_mib >= 256])
    error_message = "Each virtual machine needs at least 1 core, 1 socket and 256 MiB of memory."
  }

  validation {
    condition     = alltrue([for vm in var.virtual_machines : contains(["seabios", "ovmf"], vm.bios)])
    error_message = "bios must be seabios or ovmf."
  }

  validation {
    condition = alltrue(flatten([for vm in var.virtual_machines : [
      for disk in vm.disks : can(regex("^(scsi|virtio|sata)[0-9]+$", disk.interface)) && disk.size_gib >= 1
    ]]))
    error_message = "Each disk needs a scsi, virtio or sata interface, such as scsi0, and a size of at least 1 GiB. IDE slots are kept for the installer and cloud-init drives."
  }

  validation {
    condition     = alltrue([for vm in var.virtual_machines : length(distinct([for disk in vm.disks : disk.interface])) == length(vm.disks)])
    error_message = "A virtual machine cannot use the same disk interface twice."
  }

  validation {
    condition = alltrue(flatten([for vm in var.virtual_machines : [
      for nic in vm.network : nic.vlan_id == null ? true : (nic.vlan_id >= 1 && nic.vlan_id <= 4094)
    ]]))
    error_message = "vlan_id must be from 1 to 4094."
  }

  validation {
    condition = alltrue(flatten([for vm in var.virtual_machines : [
      for nic in vm.network : nic.mac_address == null ? true : can(regex("^[0-9A-F][02468ACE](:[0-9A-F]{2}){5}$", nic.mac_address))
    ]]))
    error_message = "mac_address must be a unicast address written as six upper-case hex pairs separated by colons, the form Proxmox VE stores."
  }

  validation {
    condition = alltrue(flatten([for vm in var.virtual_machines : vm.cloud_init == null ? [true] : [
      for ip in vm.cloud_init.ipv4 : (ip.address == "dhcp" || can(cidrnetmask(ip.address))) && (ip.gateway == null || can(cidrnetmask("${ip.gateway}/32")))
    ]]))
    error_message = "Each cloud-init ipv4 address must be \"dhcp\" or an IPv4 address in CIDR form, such as 192.0.2.10/24, and a gateway must be a plain IPv4 address."
  }

  validation {
    condition     = alltrue([for vm in var.virtual_machines : vm.cloud_init == null ? true : (length(vm.cloud_init.ssh_public_keys) == 0 || vm.cloud_init.username != null)])
    error_message = "cloud_init.ssh_public_keys needs cloud_init.username, the account the keys are installed for."
  }

  validation {
    condition     = alltrue(flatten([for vm in var.virtual_machines : [for tag in vm.tags : can(regex("^[a-z0-9][a-z0-9_.-]*$", tag))]]))
    error_message = "Tags must be lower case and use only letters, digits, underscores, dots and hyphens."
  }
}

variable "containers" {
  description = "LXC containers keyed by host name. Keep real entries in the private values file outside the repository."
  type = map(object({
    node_name        = string
    vm_id            = number
    template_file_id = string
    os_type          = optional(string, "unmanaged")
    description      = optional(string)
    tags             = optional(list(string), [])
    started          = optional(bool, true)
    start_on_boot    = optional(bool, true)
    protection       = optional(bool, true)
    unprivileged     = optional(bool, true)
    nesting          = optional(bool, false)
    cores            = number
    memory_mib       = number
    swap_mib         = optional(number, 512)
    disk = object({
      datastore_id = string
      size_gib     = number
    })
    network = optional(list(object({
      bridge       = string
      vlan_id      = optional(number)
      mac_address  = optional(string)
      firewall     = optional(bool, true)
      ipv4_address = optional(string, "dhcp")
      ipv4_gateway = optional(string)
    })), [])
    dns_domain      = optional(string)
    dns_servers     = optional(list(string), [])
    ssh_public_keys = optional(list(string), [])
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for name, ct in var.containers : can(regex("^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$", name))])
    error_message = "Each container key is its host name and must be a lower-case host name label."
  }

  validation {
    condition     = alltrue([for ct in var.containers : contains(var.nodes, ct.node_name)])
    error_message = "Every container's node_name must be one of the declared nodes."
  }

  validation {
    condition     = alltrue([for ct in var.containers : ct.vm_id >= 100 && ct.vm_id <= 999999999 && floor(ct.vm_id) == ct.vm_id])
    error_message = "vm_id must be a whole number from 100 to 999999999."
  }

  validation {
    condition = length(distinct(concat(
      [for vm in var.virtual_machines : vm.vm_id],
      [for ct in var.containers : ct.vm_id],
    ))) == length(var.virtual_machines) + length(var.containers)
    error_message = "Every guest needs its own vm_id. Two guests, virtual machine or container, share one."
  }

  validation {
    condition     = length(setintersection(keys(var.virtual_machines), keys(var.containers))) == 0
    error_message = "A name cannot be both a virtual machine and a container."
  }

  validation {
    condition     = alltrue([for ct in var.containers : ct.cores >= 1 && ct.memory_mib >= 64 && ct.swap_mib >= 0 && ct.disk.size_gib >= 1])
    error_message = "Each container needs at least 1 core, 64 MiB of memory, a swap size of 0 or more and a disk of at least 1 GiB."
  }

  validation {
    condition     = alltrue([for ct in var.containers : length(ct.network) <= 10])
    error_message = "A container can have at most 10 network interfaces, eth0 to eth9."
  }

  validation {
    condition = alltrue(flatten([for ct in var.containers : [
      for nic in ct.network : nic.vlan_id == null ? true : (nic.vlan_id >= 1 && nic.vlan_id <= 4094)
    ]]))
    error_message = "vlan_id must be from 1 to 4094."
  }

  validation {
    condition = alltrue(flatten([for ct in var.containers : [
      for nic in ct.network : nic.mac_address == null ? true : can(regex("^[0-9A-F][02468ACE](:[0-9A-F]{2}){5}$", nic.mac_address))
    ]]))
    error_message = "mac_address must be a unicast address written as six upper-case hex pairs separated by colons, the form Proxmox VE stores."
  }

  validation {
    condition = alltrue(flatten([for ct in var.containers : [
      for nic in ct.network : (nic.ipv4_address == "dhcp" || can(cidrnetmask(nic.ipv4_address))) && (nic.ipv4_gateway == null || can(cidrnetmask("${nic.ipv4_gateway}/32")))
    ]]))
    error_message = "Each ipv4_address must be \"dhcp\" or an IPv4 address in CIDR form, such as 192.0.2.20/24, and ipv4_gateway must be a plain IPv4 address."
  }

  validation {
    condition     = alltrue(flatten([for ct in var.containers : [for tag in ct.tags : can(regex("^[a-z0-9][a-z0-9_.-]*$", tag))]]))
    error_message = "Tags must be lower case and use only letters, digits, underscores, dots and hyphens."
  }
}
