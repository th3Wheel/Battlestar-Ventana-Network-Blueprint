output "vm" {
  description = "A valid virtual machine that each test case changes in one field."
  value = {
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

output "container" {
  description = "A valid container that each test case changes in one field."
  value = {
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

output "macs" {
  description = "Synthetic, locally administered MAC addresses for the MAC address checks."
  value = {
    valid      = join(":", ["02", "00", "00", "00", "00", "0A"])
    lower_case = join(":", ["02", "00", "00", "00", "00", "0a"])
    multicast  = join(":", ["03", "00", "00", "00", "00", "0A"])
  }
}
