# Rendered at run time by `just template` (op inject) and streamed to tofu as
# -var-file=<(...); the resolved value is never written to disk. Secrets live
# in the 1Password "infrastructure" vault.

hcloud_token = "op://infrastructure/hetzner-cloud/HCLOUD_TOKEN"
