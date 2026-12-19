#!/usr/bin/env bash
#
# setup_yggdrasil_debian12.sh — yggdrasil auto-setup for Debian 12 (bookworm) x64
#
# Creates a reachable yggdrasil node:
#   - fresh identity key on every run
#   - public peers in AT/DE/FR (outbound connections)
#   - inbound listeners on tcp/65534 (tls), so others can dial in
#   - admin socket on local unix socket only
#
# Prints the node public key, yggdrasil IPv6 address and an SSH example.
#
# Usage (one command, as root):
#   curl -fsSL https://raw.githubusercontent.com/z-op/yggsetup/main/setup_yggdrasil_debian12.sh | sudo bash
#
set -euo pipefail

CONF_DIR=/etc/yggdrasil
CONF_FILE="$CONF_DIR/yggdrasil.conf"
SOCK_DIR=/run/yggdrasil
SOCK="$SOCK_DIR/yggdrasil.sock"
CTL=/usr/sbin/yggdrasilctl
PEERS=(
  "tls://109.176.250.101:65534"  # Austria
  "tls://yggdrasil.su:62586"     # Germany
  "tls://51.15.204.214:54321"    # France
)
LISTEN=(
  "tls://[::]:65534"     # inbound peers, dual-stack (IPv4+IPv6)
)

log() { echo "[yggsetup] $*"; }
die() { echo "[yggsetup] ERROR: $*" >&2; exit 1; }

# --- preflight -----------------------------------------------------------
[ "$(id -u)" -eq 0 ] || die "must run as root (try: curl ... | sudo bash)"

if [ -r /etc/os-release ]; then
  . /etc/os-release
  if [ "${ID:-}" != "debian" ] || [ "${VERSION_ID:-}" != "12" ]; then
    die "this script targets Debian 12, detected: ${PRETTY_NAME:-unknown}"
  fi
fi

# --- install package -----------------------------------------------------
# Debian 12 main has yggdrasil 0.4.7, which cannot peer with the current
# network ("incompatible version"). Use bookworm-backports (0.5.x).
log "installing yggdrasil package (bookworm-backports) ..."
if ! grep -rq bookworm-backports /etc/apt/sources.list /etc/apt/sources.list.d/ 2>/dev/null; then
  log "enabling bookworm-backports repository ..."
  echo "deb http://deb.debian.org/debian bookworm-backports main" \
    > /etc/apt/sources.list.d/bookworm-backports.list
fi
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq yggdrasil/bookworm-backports iproute2
log "installed version: $(dpkg-query -W -f='${Version}' yggdrasil 2>/dev/null || echo unknown)"

# --- generate fresh identity --------------------------------------------
log "generating fresh config (new key) ..."
TMP_CONF=$(mktemp)
NEW_CONF="$TMP_CONF.new"
trap 'rm -f "$TMP_CONF" "$NEW_CONF"' EXIT
yggdrasil -genconf > "$TMP_CONF"

# -genconf prints commented JSON; pull out just the keys we need.
PRIVKEY=$(grep -oE '^[[:space:]]*PrivateKey:[[:space:]]*[0-9a-f]{128}' "$TMP_CONF" | grep -oE '[0-9a-f]{128}' || true)
PUBKEY=$(grep -oE '^[[:space:]]*PublicKey:[[:space:]]*[0-9a-f]{64}' "$TMP_CONF" | grep -oE '[0-9a-f]{64}' || true)
[ -n "$PRIVKEY" ] || die "failed to extract PrivateKey from genconf output"
[ -n "$PUBKEY" ] || PUBKEY=${PRIVKEY:64}

# --- write config (pure JSON, hand-built: known-good schema) ------------
mkdir -p "$CONF_DIR"
if [ -f "$CONF_FILE" ]; then
  BAK="$CONF_FILE.bak.$(date +%Y%m%d-%H%M%S)"
  mv "$CONF_FILE" "$BAK"
  log "existing config backed up to $BAK"
fi

{
  echo "{"
  echo "  \"PrivateKey\": \"$PRIVKEY\","
  echo "  \"Peers\": ["
  for i in "${!PEERS[@]}"; do
    comma=","
    [ "$i" -eq $((${#PEERS[@]} - 1)) ] && comma=""
    echo "    \"${PEERS[$i]}\"$comma"
  done
  echo "  ],"
  echo "  \"Listen\": ["
  for i in "${!LISTEN[@]}"; do
    comma=","
    [ "$i" -eq $((${#LISTEN[@]} - 1)) ] && comma=""
    echo "    \"${LISTEN[$i]}\"$comma"
  done
  echo "  ],"
  echo "  \"MulticastInterfaces\": [],"
  echo "  \"IfName\": \"auto\","
  echo "  \"IfMTU\": 65535,"
  echo "  \"NodeInfoPrivacy\": true,"
  echo "  \"AdminListen\": \"unix://$SOCK\""
  echo "}"
} > "$NEW_CONF"
install -o root -g yggdrasil -m 0640 "$NEW_CONF" "$CONF_FILE"
log "config written to $CONF_FILE"

# --- start ---------------------------------------------------------------
mkdir -p "$SOCK_DIR"
chown yggdrasil:yggdrasil "$SOCK_DIR"
if [ -d /run/systemd/system ]; then
  log "starting via systemd ..."
  systemctl enable yggdrasil >/dev/null 2>&1 || true
  systemctl restart yggdrasil
else
  # no systemd (container): stop any old instance, run directly
  log "no systemd detected, starting yggdrasil directly ..."
  for p in /proc/[0-9]*; do
    if [ "$(cat "$p/comm" 2>/dev/null)" = yggdrasil ]; then
      kill "${p#/proc/}" 2>/dev/null || true
    fi
  done
  sleep 1
  rm -f "$SOCK"
  setsid /usr/sbin/yggdrasil -useconffile "$CONF_FILE" >/var/log/yggdrasil.log 2>&1 &
fi

# --- wait for node -------------------------------------------------------
log "waiting for node to come up ..."
YGG_IP=""
for i in $(seq 1 20); do
  sleep 2
  if [ -z "$YGG_IP" ]; then
    YGG_IP=$(ip -6 -o addr show scope global 2>/dev/null \
      | awk '$2 ~ /^tun/ {print $4; exit}' || true)
  fi
  [ -n "$YGG_IP" ] && break
done

[ -n "$YGG_IP" ] || die "tun interface did not get a yggdrasil address; check logs"

# --- result --------------------------------------------------------------
echo
log "=============================================="
log "  PUBLIC KEY : $PUBKEY"
log "  YGGDRASIL IP: $YGG_IP"
log "=============================================="
YGG_ADDR=${YGG_IP%/*}
log "ssh via ygg: ssh <user>@$YGG_ADDR"
log "inbound listener: tls://[::]:65534 (dual-stack)"
if $CTL -endpoint "unix://$SOCK" getPeers >/dev/null 2>&1; then
  log "peers:"
  $CTL -endpoint "unix://$SOCK" getPeers 2>/dev/null || true
else
  log "admin socket not answering yet; check logs"
fi