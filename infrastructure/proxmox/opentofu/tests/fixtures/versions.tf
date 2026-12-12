terraform {
  required_version = ">= 1.10.0"

  # The test file's mock provider is passed to every run, so this module names
  # the same provider source even though it creates no resources. Keep the
  # version in step with ../../versions.tf.
  required_providers {
    # tflint-ignore: terraform_unused_required_providers
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.125.1"
    }
  }
}
