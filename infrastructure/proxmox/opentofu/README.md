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
`~`, a broken symlink, or any path that resolves inside the repository. `plan` and `apply`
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
2. In Proxmox, create an API token for a dedicated user with only the privileges the
   provider needs (VM and container allocation, datastore allocation, `Sys.Audit`), with
   privilege separation on.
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
maps, VLAN tags must be 1 to 4094, addresses must be `dhcp` or CIDR, and a pinned MAC
address must be upper case. Every managed guest gets the `opentofu` tag.

Existing guests that were made by hand must be imported before the first apply, or OpenTofu
will try to create them again. Add an `import` block for each one in a file outside the
repository, run `task opentofu:plan`, and check that the plan shows only imports and no
replacements.

## Adding a node to the cluster

Joining a node is done on the node itself, not in OpenTofu:

1. Install Proxmox VE on the new machine and give it its management address.
2. On the new node, run `pvecm add <address-of-an-existing-node>` and confirm the
   fingerprint against the existing node.
3. Add the node's name to `nodes` in your values file.
4. Run `task opentofu:plan`. The `declared_nodes_joined_cluster` and
   `declared_nodes_online` checks warn if a declared node is missing or offline, and the
   `missing_nodes` output should be empty.

## Tests

`tests/*.tftest.hcl` run against a mocked provider, so they need no cluster and no
credentials. CI runs the same checks as `task opentofu:check`.
