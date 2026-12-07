# Supplied from 1Password: the mise tf:* tasks render terraform.tfvars.tpl with
# op inject and pass it as -var-file=<(...).
variable "hcloud_token" {
  description = "Hetzner Cloud API token (read/write) for the german-vps project."
  type        = string
  sensitive   = true
}

# Break-glass / rebuild switch. Public SSH is closed: day-to-day access is the
# site-to-site tunnel (vps.internal) or the tailnet. Flip this on when both are
# unavailable, or to bootstrap a freshly rebuilt box (it has no tunnel or
# tailscale until ansible has run):
#   mise run tf:apply -var allow_public_ssh=true
# then flip it off again with a plain `mise run tf:apply`.
variable "allow_public_ssh" {
  description = "Open 22/tcp to the world on the Hetzner Cloud firewall."
  type        = bool
  default     = false
}
