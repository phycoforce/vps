# Rendered at run time by the hidden mise `template` task (op inject), held in
# memory and streamed to tofu as -var-file=<(...); the resolved value is never
# written to disk. Secrets live in the 1Password "infrastructure" vault.

hcloud_token = "op://infrastructure/hetzner-cloud/HCLOUD_TOKEN"
