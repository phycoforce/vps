set default-list
set quiet
set script-interpreter := ['bash', '-euo', 'pipefail']
set shell := ['bash', '-euo', 'pipefail', '-c']

tofu := 'nix shell nixpkgs#opentofu --command'
vars := '-var-file=<(just template "' + source_directory() / 'terraform.tfvars.tpl' + '")'

[doc('Apply Hetzner infra changes (token from 1Password)')]
apply *args:
    {{ tofu }} tofu apply {{ vars }} {{ args }}

[doc('Re-init providers after changing versions.tf')]
init:
    {{ tofu }} tofu init

[doc('Preview Hetzner infra changes (token from 1Password)')]
plan *args:
    {{ tofu }} tofu plan {{ vars }} {{ args }}
