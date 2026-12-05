# Rendered at play start by the "Load secrets from 1Password" pre-task in
# site.yml (op inject, piped straight into Ansible); the resolved values are
# never written to disk. Secrets live in the 1Password "infrastructure" vault.
# Keep every value double-quoted.

# Tailscale OAuth client key (tskey-client-...), used only for (re)registration.
# Generate in the Tailscale admin console with tag:container.
tailscale_authkey: "op://infrastructure/german-vps/TAILSCALE_AUTHKEY"

# shadowsocks-2022 pre-shared key for sing-box (openssl rand -base64 32).
# Rotating it requires updating every client (mihomo in home-ops).
shadowsocks_psk: "op://infrastructure/german-vps/SHADOWSOCKS_PSK"

# WireGuard pre-shared key for the site-to-site tunnel (wg genpsk). The same
# item feeds the router in mikrotik-terraform, so both ends always agree.
wg_vps_psk: "op://infrastructure/wireguard-vps/PSK"

# Ubuntu Pro token from https://ubuntu.com/pro/dashboard (free for personal use).
# Replace the reference with "" to skip attaching.
ubuntu_pro_token: "op://infrastructure/german-vps/UBUNTU_PRO_TOKEN"
