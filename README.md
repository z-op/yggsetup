# yggsetup

One-command yggdrasil setup for Debian 12 (bookworm) x64.

Creates an **outbound-only** yggdrasil node:

- fresh identity key on every run
- yggdrasil 0.5.x from `bookworm-backports` (main has 0.4.7, which cannot
  peer with the current network)
- public peers in AT / DE / FR (outbound connections only)
- no public listeners (`Listen: []`) — nobody can dial in
- admin socket on local unix socket only (`/run/yggdrasil/yggdrasil.sock`)

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/z-op/yggsetup/main/setup_yggdrasil_debian12.sh | sudo bash
```

At the end the script prints the node **public key** and its **yggdrasil IPv6 address**.

## Manage

```bash
sudo /usr/sbin/yggdrasilctl -endpoint unix:///run/yggdrasil/yggdrasil.sock getSelf
sudo /usr/sbin/yggdrasilctl -endpoint unix:///run/yggdrasil/yggdrasil.sock getPeers
```

Config: `/etc/yggdrasil/yggdrasil.conf`. Previous config is backed up as
`yggdrasil.conf.bak.<timestamp>` on every run (each run generates a new key).