## 🧰 Tech Stack Baseline

This document is the canonical tech stack reference for both humans and agents.
If stack details change, update this file first.

### 📦 Core Stack

- **Primary Languages**: Python 3.14+, TypeScript 5+, Bash (prefer POSIX-compliant shell scripts where feasible)
- **Infrastructure as Code**: OpenTofu with the `bpg/proxmox` provider for Proxmox VE guests (`infrastructure/proxmox/opentofu/`)

### ✅ Quality Tooling

- **Linting**: ansible-lint (Ansible), ShellCheck (Bash), Ruff (Python), ESLint (TypeScript), tofu fmt / tofu validate / tflint (OpenTofu)
- **Testing**: Molecule (Ansible), BATS (Bash), pytest (Python), Vitest (TypeScript), tofu test (OpenTofu)

### 🧭 Scope and Intent

- This baseline applies to repository-wide implementation and review guidance.
- Exceptions should be documented in the affected component docs and linked from the change record.
