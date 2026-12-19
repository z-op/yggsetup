# yggsetup

One-command yggdrasil setup for Debian 12 (bookworm) x64.

Creates a **reachable** yggdrasil node:

- fresh identity key on every run
- yggdrasil 0.5.x from `bookworm-backports` (main has 0.4.7, which cannot
  peer with the current network)
- public peers in AT / DE / FR (outbound connections)
- inbound listener on `tls://[::]:65534` (dual-stack) — other nodes can
  dial in directly over IPv4 or IPv6
- admin socket on local unix socket only (`/run/yggdrasil/yggdrasil.sock`)

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/z-op/yggsetup/main/setup_yggdrasil_debian12.sh | sudo bash
```

At the end the script prints the node **public key**, its **yggdrasil IPv6
address** and an `ssh` example. SSH over yggdrasil works with default sshd
(it listens on all addresses, including the ygg one). If a firewall with
default-deny is present, allow tcp/22 on tun0 (and 65534/tcp for direct
inbound peerings).

## Manage

```bash
sudo /usr/sbin/yggdrasilctl -endpoint unix:///run/yggdrasil/yggdrasil.sock getSelf
sudo /usr/sbin/yggdrasilctl -endpoint unix:///run/yggdrasil/yggdrasil.sock getPeers
```

Config: `/etc/yggdrasil/yggdrasil.conf`. Previous config is backed up as
`yggdrasil.conf.bak.<timestamp>` on every run (each run generates a new key).