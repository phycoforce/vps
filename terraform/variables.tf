# Break-glass / rebuild switch. Public SSH is closed: day-to-day access is the
# site-to-site tunnel (vps.internal) or the tailnet. Flip this on when both are
# unavailable, or to bootstrap a freshly rebuilt box (it has no tunnel or
# tailscale until ansible has run):
#   just tf apply -var allow_public_ssh=true
# then flip it off again with a plain `just tf apply`.
variable "allow_public_ssh" {
  description = "Open 22/tcp to the world on the Hetzner Cloud firewall."
  type        = bool
  default     = false
}
