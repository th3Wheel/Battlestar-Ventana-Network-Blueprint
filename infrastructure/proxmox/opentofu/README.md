# Proxmox VE as code (OpenTofu)

OpenTofu definitions for the Proxmox VE cluster. This folder holds code and placeholders
only. Real endpoints, node names, addresses, VLANs and MAC addresses live in a values file
outside the repository, and state and plans are written outside it too.

## What lives where

| Item                 | Location                                                      | Override env var     |
| -------------------- | ------------------------------------------------------------- | -------------------- |
| Real values          | `~/.config/battlestar-ventana/proxmox.local.tfvars`           | `PROXMOX_TFVARS`     |
| Encrypted state      | `~/.local/state/battlestar-ventana/proxmox/terraform.tfstate` | `PROXMOX_TOFU_STATE` |
| Encrypted saved plan | `~/.local/state/battlestar-ventana/proxmox/proxmox.tfplan`    | `PROXMOX_TOFU_PLAN`  |
| API token            | `PROXMOX_VE_API_TOKEN` (from 1Password via `op run`)          |                      |
| State passphrase     | `TF_VAR_state_passphrase` (from 1Password via `op run`)       |                      |

Overrides must be absolute paths. `task opentofu:guard` refuses a relative path, a literal
`~`, a broken symlink, an existing file with other hard links, or any path that resolves
inside the repository. `plan` and `apply`
run `init` first, so a state path that changed since the last `init` stops with an error
instead of starting from empty state. `.gitignore` and the local-files policy also reject
`*.tfvars`, `*.tfplan`, `*.tfstate` and `.terraform/`.

State and plans are encrypted with AES-GCM using a key derived from the passphrase.
Encryption is enforced, so OpenTofu refuses to write either in clear text.

## One-time setup

1. Install the tools from signed packages:
   - macOS: `brew install opentofu tflint`
   - Debian or Ubuntu: add the OpenTofu apt repository with its signing keys as described
     in the OpenTofu installation guide, then `sudo apt install tofu`. Install tflint from
     its GitHub release after checking the published checksum.
   - 1Password CLI (`op`) from the 1Password signed package repository.
2. In Proxmox, create a dedicated user, a custom role with only what this module's VMs and
   containers need, and an API token with privilege separation on (the default). A
   separated token can only use permissions that both it and its user hold, so grant the
   role to both. For example:

   ```sh
   pveum user add opentofu@pve
   pveum role add OpenTofu --privs "Datastore.AllocateSpace Datastore.Audit SDN.Use Sys.Audit VM.Allocate VM.Audit VM.Config.CDROM VM.Config.CPU VM.Config.Cloudinit VM.Config.Disk VM.Config.HWType VM.Config.Memory VM.Config.Network VM.Config.Options VM.GuestAgent.Audit VM.Migrate VM.PowerMgmt"
   pveum user token add opentofu@pve tofu --privsep 1
   pveum acl modify / --users opentofu@pve --roles OpenTofu
   pveum acl modify / --tokens 'opentofu@pve!tofu' --roles OpenTofu
   ```

   That privilege list is a starting point for this module only. If a plan or apply is
   refused for a missing privilege, add that one privilege to the role.

3. Store the token and a long random state passphrase in 1Password.
4. Copy the examples out of the repository and fill them in:

   ```sh
   mkdir -p ~/.config/battlestar-ventana
   cp infrastructure/proxmox/opentofu/examples/proxmox.tfvars.example \
      ~/.config/battlestar-ventana/proxmox.local.tfvars
   cp infrastructure/proxmox/opentofu/examples/opentofu.op.env.example \
      ~/.config/battlestar-ventana/opentofu.op.env
   chmod 600 ~/.config/battlestar-ventana/*
   ```

## Everyday use

```sh
task opentofu:check                                  # fmt, validate, tofu test, tflint (no cluster access)
op run --env-file ~/.config/battlestar-ventana/opentofu.op.env -- task opentofu:init
op run --env-file ~/.config/battlestar-ventana/opentofu.op.env -- task opentofu:plan
op run --env-file ~/.config/battlestar-ventana/opentofu.op.env -- task opentofu:apply
```

`plan` reads the cluster and writes a saved plan. Read it before `apply`. `apply` asks for
confirmation, applies exactly that saved plan and then deletes it.

## Defining guests

Virtual machines and LXC containers are declared as two maps, `virtual_machines` and
`containers`, in your private values file. Each key is the guest's name. See
`examples/guests.tfvars.example` for the shape. Inputs are checked before anything is
planned: every guest must sit on a declared node, `vm_id` values must be unique across both
maps, VLAN tags must be 1 to 4094, addresses must be `dhcp` or IPv4 CIDR, and a pinned MAC
address must be a unicast address in upper case. Every managed guest gets the `opentofu` tag.

Defaults worth knowing:

- `protection` is on, so Proxmox refuses to delete a guest until you turn it off for that
  guest.
- Changing `node_name` migrates the guest to the other node instead of recreating it.
- Shrinking a container's disk replaces the container. Always read the plan for
  replacements before applying.
- The QEMU guest agent is off. Turn on `agent_enabled` only for a VM whose image runs the
  agent, or create and refresh will wait for it.
- Cloud-init uses the `ide0` slot and an installer ISO uses `ide2`, so data disks must be
  `scsi`, `virtio` or `sata`.

## Importing guests made by hand

Guests that already exist must be imported into state before the first apply, or OpenTofu
will try to create them again. Add the guest to your values file, then import it by node and
ID:

```sh
op run --env-file ~/.config/battlestar-ventana/opentofu.op.env -- task opentofu:init
op run --env-file ~/.config/battlestar-ventana/opentofu.op.env -- \
  tofu -chdir=infrastructure/proxmox/opentofu import \
  -var-file="$HOME/.config/battlestar-ventana/proxmox.local.tfvars" \
  'proxmox_virtual_environment_vm.this["app-vm-01"]' pve-node-01/4101
```

Use `proxmox_virtual_environment_container.this["name"]` for a container. Then run
`task opentofu:plan` and adjust the values file until the plan shows no replacements. Small
in-place changes, such as adding the `opentofu` tag, are expected.

## Adding a node to the cluster

Joining a node is done on the node itself, not in OpenTofu:

1. Install Proxmox VE on the new machine and give it its management address.
2. On the new node, run `pvecm add <address-of-an-existing-node>` and confirm the
   fingerprint against the existing node.
3. Add the node's name to `nodes` in your values file.
4. Run `task opentofu:plan`. The `declared_nodes_joined_cluster` and
   `declared_nodes_online` checks warn if a declared node is missing or offline, and the
   `missing_nodes` output should be empty. A plan that places a guest on a node that is
   missing or offline stops with an error instead, so it can't be saved or applied. The
   same applies to guests already on a node that goes offline: plans stop until the node
   is back or its guests are moved off it.

## Tests

`tests/*.tftest.hcl` run against a mocked provider, so they need no cluster and no
credentials. CI runs the same checks as `task opentofu:check`.
