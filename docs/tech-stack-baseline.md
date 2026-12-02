## 🧰 Tech Stack Baseline

This document is the canonical tech stack reference for both humans and agents.
If stack details change, update this file first.

### 📦 Core Stack

- **Primary Languages**: Python 3.14+, TypeScript 7+, Bash (prefer POSIX-compliant shell scripts where feasible)
- **TypeScript**: TypeScript 7 (`tsc`) for type checking and in the editor. typescript-eslint can't use TypeScript 7 until it ships an API (expected in 7.1), so projects with typed linting also install TypeScript 6 under the `typescript` name through `@typescript/typescript6`; see [`wsl/vscode-profile/`](../wsl/vscode-profile/README.md)
- **Node.js**: Node.js 26 LTS, managed by mise (installed from apt) and pinned per project with `.node-version`
- **Editor extensions**: Visual Studio Code extensions are listed once in [`wsl/vscode-profile/vscode-extensions.json`](../wsl/vscode-profile/vscode-extensions.json), each marked for Windows, WSL or SSH hosts; Python extensions are WSL-only, and SSH hosts get only Prettier and YAML

### ✅ Quality Tooling

- **Linting**: ansible-lint (Ansible), ShellCheck (Bash), Ruff (Python), ESLint (TypeScript), tflint (Terraform)
- **Formatting**: Prettier (JavaScript, TypeScript, JSON, YAML including Home Assistant YAML), Ruff (Python); Jinja templates in `ha/templates/` use djlint
- **Testing**: Molecule (Ansible), BATS (Bash), pytest (Python), Vitest (TypeScript), Terratest (Terraform)

### 🧭 Scope and Intent

- This baseline applies to repository-wide implementation and review guidance.
- Exceptions should be documented in the affected component docs and linked from the change record.
