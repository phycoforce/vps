# german-vps — Hetzner VPS automation

Ansible-managed configuration for the Hetzner Cloud server at `91.98.64.214`
(CAX-class, **arm64**, 2 vCPU / 4 GB / 40 GB, Nuremberg, Ubuntu 24.04 LTS).
The box runs rootful podman containers via quadlets:

| Service   | Image                                  | Purpose                                   | Exposure |
|-----------|----------------------------------------|-------------------------------------------|----------|
| tailscale | `ghcr.io/tailscale/tailscale:latest`   | Tailnet exit node (`german-vps`)          | outbound only (userspace/netstack) |
| sing-box  | `ghcr.io/sagernet/sing-box:v1.13.14`   | shadowsocks-2022 proxy exit (host network) | 3128/tcp from the k8s nodes via `wg0` only |

Public ingress is **only `51820/udp`** (the WireGuard tunnel from home). SSH
goes through the tunnel (`vps.internal`) or the tailnet; see
[Break-glass access](#break-glass-access) if both are down.
| ~~squid~~ | retired 2026-06-30                     | basic-auth forward proxy → see `archive/` | — |

## Repository layout

```
ansible/     config *inside* the box — playbook, roles, inventory
terraform/   Hetzner resources *around* it — OpenTofu, local state
cloud-init/  day-0 user data, consumed by terraform on a rebuild
scripts/     verify.sh health checks, apply.sh wrapper
.mise/       task definitions (mise run …)
archive/     retired configs kept for reference
```

## Secrets

All secrets live in the 1Password **`infrastructure`** vault; the repo holds
only `op://` references in two committed templates, resolved with `op inject`
at run time and streamed to the tool, so no resolved value is ever written to
disk:

| Template                         | Consumer  | Items |
|----------------------------------|-----------|-------|
| `ansible/secrets.yml.tpl`        | Ansible: the play's first pre-task pipes `op inject` into `set_fact` | `german-vps` (`TAILSCALE_AUTHKEY`, `SHADOWSOCKS_PSK`, `UBUNTU_PRO_TOKEN`), `wireguard-vps` (`PSK`) |
| `terraform/terraform.tfvars.tpl` | OpenTofu: the `tf:*` tasks render it with the hidden `template` task into a variable (so a failed `op inject` stops the task), then pass `-var-file=<(printf …)` | `hetzner-cloud` (`HCLOUD_TOKEN`) |

`op` authenticates through the 1Password desktop app's CLI integration, so
the first call in each terminal waits for an approval on screen. Nothing else
(no Connect server, service account or env file) is involved, and the
`infrastructure` vault is workstation-only: never grant it to the 1Password
Connect server, which the cluster also uses. `wireguard-vps/PSK` is shared
with the router in the mikrotik-terraform repo, so both tunnel ends read the
same item. Item titles are lowercase-kebab with UPPER_SNAKE fields (bare
`op://` references can't contain spaces). Read one by hand with
`op read op://infrastructure/<item>/<FIELD>`.

Rendered values still end up where the tools put them: in the files on the
box, and in any saved `tofu plan -out` file (plans embed variable values;
`*.tfplan` is gitignored). The state doesn't hold the token.

## Usage

```sh
mise run ansible:syntax   # lint the playbook
mise run ansible:check    # dry run
mise run ansible:apply    # converge the server (idempotent, re-run any time)
mise run verify           # post-apply health checks (plain ssh, no ansible)
```

Tasks live in `.mise/config.toml` (`mise tasks` lists them). mise only loads
it once trusted, so run `mise trust` once per checkout. Extra arguments go
straight through to `ansible-playbook`/`tofu` (`-l`, `--tags`, `-target=…`,
`-var …`); put `--` in front to forward `-h`/`--help`.

Ansible is provided ad hoc through nix (`nix shell nixpkgs#ansible`); nothing
else is required locally beyond `mise`, `ssh` and the private key
`~/.ssh/id_homelab`.

Ansible and `verify.sh` reach the box as `vps.internal` over the tunnel, so
run them from home (TRUSTED VLAN). Away from home, go over the tailnet:
`mise run ansible:apply -e ansible_host=100.120.185.89` and
`VPS_HOST=100.120.185.89 mise run verify`. Changes to `wg0` itself are best
applied over the tailnet: recreating the interface drops the tunnel until
the router's next keepalive (≤ 25 s).

## Break-glass access

In order of preference, if `vps.internal` stops answering:

1. **Tailnet SSH** — `ssh aaron@100.120.185.89` (or `german-vps.tailba8af.ts.net`).
   Independent of the tunnel, ufw and fail2ban (it arrives over loopback).
2. **Reopen public SSH** (ufw and sshd still allow 22, only the Hetzner
   firewall blocks it): `mise run tf:apply -var allow_public_ssh=true`, or with no
   workstation, in the Hetzner Cloud console: *Firewalls → firewall-1 →
   Rules → Inbound → Add rule*: TCP, port 22, source *Any IPv4* + *Any IPv6*,
   save. Close it again afterwards with a plain `mise run tf:apply` (that also
   reverts a console edit).
3. **Console** — both accounts have locked passwords, so first *Servers →
   ubuntu-4gb-nbg1-4 → Rescue → Reset root password* (works via the running
   qemu-guest-agent), then open the console (the `>_` button) and log in as
   root. Last resort: *Rescue → Enable rescue & power cycle* and mount the
   disk.

## Infrastructure layer (OpenTofu)

`terraform/` manages the Hetzner Cloud resources themselves — the server,
its two primary IPs, the cloud firewall (22/tcp, 3128/tcp+udp) and the SSH
key — all imported from the pre-existing project on 2026-07-02 (state shows
them as adopted; nothing was recreated). Ansible remains the config layer
*inside* the box; OpenTofu owns everything *around* it.

```sh
mise run tf:plan          # preview infra drift/changes
mise run tf:apply         # apply them (tofu asks for approval)
mise run tf:init          # after changing versions.tf (add -upgrade to bump)
```

The API token comes from 1Password (`hetzner-cloud/HCLOUD_TOKEN`, see
[Secrets](#secrets)) as the sensitive `hcloud_token` variable. Raw
equivalent from `terraform/`:
`tofu plan -var-file=<(op inject -i terraform.tfvars.tpl)`.

State is local (`terraform/terraform.tfstate`, gitignored) — treat it as the
machine-local source of truth; only `.terraform.lock.hcl` is committed.
Gotchas baked into the config:

- Deletion is guarded twice: `prevent_destroy` stops tofu itself, and
  Hetzner-side `delete_protection` (plus `rebuild_protection` on the server,
  enabled 2026-07-02) blocks console/API/hcloud-CLI deletions. Any
  intentional teardown means flipping both layers off first.
- `ssh_keys`/`user_data` are create-time-only in the hcloud API and are
  `ignore_changes`d — they exist so a from-scratch rebuild picks up
  `cloud-init/user-data.yaml` automatically.
- There is deliberately **no `public_net` block** on the server: adding one to
  an adopted *running* server makes the provider power the box off and
  unassign/**delete** the live primary IP. The IPs are standalone resources;
  their assignment stays untouched. (Adding the block at *create* time — a
  disaster-recovery rebuild — is safe and reuses the IPs.)
- Both primary IPs are durable assets (`auto_delete=false` + delete
  protection, set 2026-07-02): the addresses outlive the server and get
  re-attached on a rebuild.

## What the playbook manages

- **base** — packages, Hetzner NTP, `needrestart` auto-restart, 2 GB swap file
  (`vm.swappiness=10`), network-hardening sysctls.
- **updates** — unattended-upgrades (security + `-updates` origins, unused
  kernel/dependency cleanup, auto-reboot 04:00) and Ubuntu Pro: attaches with
  `ubuntu_pro_token` from secrets and enables `esm-infra`/`esm-apps`.
- **ssh** — `/etc/ssh/sshd_config.d/10-hardening.conf`: key-only auth
  (`PasswordAuthentication no`), `PermitRootLogin no`, `AllowUsers aaron`,
  no X11, tighter auth limits. Removes root's `authorized_keys`.
  (The 2025 cloud-init `sed` hardening never actually applied — this fixes it.)
- **podman** — the two quadlets, `/opt` payload dirs, sing-box config
  (PSK templated from secrets, 0600), Tailscale auth key in root-only
  `/etc/default/tailscale-container` instead of inline in the quadlet
  (with `TS_AUTH_ONCE=true`, so rotating the key can't crash-loop restarts),
  forwarding sysctls (only needed by bridge containers — both use the host
  network now; tailscale runs userspace netstack), `podman-auto-update.timer`.
- **firewall** — ufw: default deny in/routed, `limit 22/tcp`,
  allow `3128/tcp+udp` (public until mihomo uses the tunnel) and 3128/tcp on
  `wg0` from the k8s nodes (`wg_k8s_node_ips`),
  `51820/udp` for the tunnel, and SSH from home TRUSTED on `wg0` (inserted
  as rule 1 so it skips the rate limit), with an auto-rollback guard around
  the first enable. fail2ban sshd jail (systemd backend, incremental bans,
  never bans TRUSTED or the tunnel transit net).
- **wireguard** — site-to-site tunnel to the home MikroTik (`wg-vps` there):
  native systemd-networkd `wg0` (`10.255.0.2/30`, `51820/udp`, MTU 1420),
  private key generated on the box (never leaves it), PSK from secrets. Home
  always initiates (dynamic IP), so the peer has no Endpoint. Only
  `wg_home_cidrs` (TRUSTED `10.0.10.0/24`) is routed into the tunnel. An
  nftables table `inet wg_guard` (`wg-guard.service`) drops every *new*
  connection from this box into the tunnel — it sits ahead of
  ufw/netavark, so containers and tailscaled can't reach into home even if
  the router's rules are relaxed. sing-box also rejects private destinations.
  The play prints the public key the router needs.
- **cleanup** — removes the retired squid quadlet/mask/images//opt/squid,
  the stale podman-1.x `libpod.conf`, and scrubs the squid password from
  root's bash history.

## Update automation (already in place, now codified)

- OS packages: `unattended-upgrades` daily; auto-reboot at 04:00 when needed.
- Container images: `podman-auto-update.timer` nightly (`AutoUpdate=registry`);
  tailscale tracks `:latest`, sing-box is pinned (`singbox_image` in
  `ansible/group_vars/all.yml` — bump it there and re-apply).

## Rebuild from scratch (disaster recovery)

1. Recreate through OpenTofu. (If this is an intentional rebuild rather than
   a dead box, first set `delete_protection`/`rebuild_protection` to `false`
   and `mise run tf:apply` before deleting anything.) The primary IPs survive the box
   (`auto_delete=false` + delete protection), so only the server is replaced:
   `tofu state rm hcloud_server.vps`, delete its stale `import` block from
   `imports.tf`, and add a `public_net` block to the server resource
   referencing `hcloud_primary_ip.ipv4.id` / `hcloud_primary_ip.ipv6.id` —
   safe here because it applies at create time; the hazard documented in
   `main.tf` only concerns adding the block to a live adopted server. Then
   `mise run tf:apply` — the replacement comes up on the **same addresses**, with
   server type, image, location, firewall attachment, SSH key and
   `cloud-init/user-data.yaml` all from `terraform/main.tf`. If the create
   fails because cax11 is sold out (it often is), bump `server_type` to
   cax21. Apply with `-var allow_public_ssh=true`: the new box has no tunnel
   or tailscale until ansible has run, so public SSH is the only way in.
2. Run ansible against the public IP: add `-e ansible_host=91.98.64.214` to
   the commands in step 4 (and `VPS_HOST=91.98.64.214` for verify) — the
   addresses are reused, but `vps.internal` only works once step 6 is done.
3. Secrets: put a new Tailscale auth key (tag:container) in 1Password
   `german-vps/TAILSCALE_AUTHKEY` (or restore `/opt/tailscale` to keep the
   node identity). Leave `SHADOWSOCKS_PSK` alone so clients keep working, and
   `wireguard-vps/PSK` too: the router reads the same item.
4. `mise run ansible:apply && mise run verify`.
5. Fresh Tailscale registrations: approve the exit node in the admin console.
6. Site-to-site tunnel: the new box generates a **new WireGuard keypair**
   (the private key never leaves the box, so it can't be restored). Copy the
   public key the play prints at the end (`german-vps WireGuard public key:
   …`, or `sudo wg show wg0 public-key`) into the `german-vps` peer in the
   mikrotik-terraform repo and apply it there. Home initiates, so the
   tunnel comes up within ~25 s; `verify.sh` warns until it does.
7. Once `ssh vps.internal` works, close public SSH again: `mise run tf:apply`.

## Security posture notes

- Ingress is filtered twice: the Hetzner Cloud firewall (only `51820/udp`,
  plus 22 when `allow_public_ssh` is set) **and** ufw on the host (22
  rate-limited from anywhere so the break-glass works, 3128 only from the k8s
  nodes on `wg0`, 51820/udp).
- **ufw can't filter container traffic.** netavark's `NETAVARK_FORWARD` jump
  is the first rule in `FORWARD`, ahead of every ufw chain, so `ufw route`
  rules never see container egress. Anything that must constrain containers
  goes in its own nftables table at a priority below 0 (see `wg_guard`).
- Tailnet SSH arrives at sshd from `127.0.0.1` (tailscale's userspace
  netstack forwards it over loopback): ufw doesn't filter it and fail2ban's
  `ignoreself` never bans it, so it stays a working way in whatever the
  firewall state. Tailnet ACLs are the only control on it.
- Never enable the stock `nftables.service`: `/etc/nftables.conf` starts with
  `flush ruleset` and would wipe ufw's, netavark's and `wg_guard`'s rules.
- **After any manual `ufw reload`/`ufw disable && enable`, run
  `sudo podman network reload --all`** — ufw's iptables-restore flushes
  netavark's FORWARD rules. Nothing depends on them while no container uses
  the podman bridge, but a future bridge container would break until they're
  re-added. The playbook does this automatically on every apply.
- All accounts have locked passwords; auth is a single RSA-2048 key. Consider
  rotating to ed25519 (`ssh-keygen -t ed25519`), adding the new public key to
  `ansible/group_vars/all.yml` + Hetzner console, applying, then removing the
  old one.
- `AllowTcpForwarding`/`AllowAgentForwarding` remain enabled deliberately
  (useful for tunnels); flip them in `ansible/roles/ssh/files/10-hardening.conf`
  if unused.
- Container supply chain: images are pulled unsigned
  (`policy.json = insecureAcceptAnything`, podman default) and tailscale tracks
  `:latest` nightly — accepted trade-off for hands-off updates.
- **Follow-ups after first apply** (one-time, manual):
  - Rotate the Tailscale OAuth key in the admin console (the old one sat
    world-readable in the quadlet since 2025) and update
    `german-vps/TAILSCALE_AUTHKEY` in 1Password.
  - Consider rotating `german-vps/SHADOWSOCKS_PSK` (`openssl rand -base64 32`)
    and updating your client configs.
