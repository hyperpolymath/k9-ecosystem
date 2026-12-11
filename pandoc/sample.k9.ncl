# SPDX-License-Identifier: MPL-2.0
# hello.k9.ncl - Example K9 Self-Validating Component
#
# This is a minimal .k9 component demonstrating the pedigree structure.
# It validates itself against the pedigree schema.

let pedigree = import "../pedigree.ncl" in

pedigree.K9Pedigree & {
  metadata = {
    name = "hello-k9",
    version = "1.0.0-alpha",
    description = "A minimal K9 component that says hello",
  },

  policy = {
    trust_level = 'Yard,
    capabilities = [],
    target = {
      os = 'Linux,
      is_edge = false,
      requires_podman = false,
    },
  },

  validation_contract = {
    checksum = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
    pedigree_version = "1.0.0",
  },

  recovery_recipe = {},
  signature = {},
  docs_rationale = {},

  deploy_recipe = {
    install = "echo 'Hello from K9!'",
    validate = "nickel typecheck examples/hello.k9.ncl",
    deploy = "echo 'K9 deployed successfully'",
    migrate = "echo 'No migration needed'",
  },
}
