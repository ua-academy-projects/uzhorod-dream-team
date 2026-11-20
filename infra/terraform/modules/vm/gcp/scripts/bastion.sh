#!/usr/bin/env bash
set -Eeuo pipefail

: "${PROJECT_ID:?Set PROJECT_ID in the startup environment.}"
: "${AUTH_KEY_SECRET:?Set AUTH_KEY_SECRET in the startup environment.}"
: "${ROUTER_TAG:?Set ROUTER_TAG in the startup environment.}"
: "${ROUTER_HOSTNAME:?Set ROUTER_HOSTNAME in the startup environment.}"
: "${ADVERTISE_ROUTES:?Set ADVERTISE_ROUTES in the startup environment.}"
: "${PERMIT_OPEN:?Set PERMIT_OPEN in the startup environment.}"

readonly METADATA=http://metadata.google.internal/computeMetadata/v1
readonly SECRET_URL=https://secretmanager.googleapis.com/v1/projects/$PROJECT_ID/secrets/$AUTH_KEY_SECRET/versions/latest:access
readonly KEY_ATTEMPTS=30
readonly KEY_RETRY_SECONDS=10

fail() { echo "$*" >&2; exit 1; }

read_auth_key() {
  local token
  token=$(curl -fsS -H 'Metadata-Flavor: Google' "$METADATA/instance/service-accounts/default/token" | jq -er '.access_token')
  printf 'Authorization: Bearer %s\n' "$token" | curl -fsS -H @- "$SECRET_URL" | jq -er '.payload.data' | base64 -d
}

configure_ssh() {
  cat > /etc/ssh/sshd_config.d/00-kyiv-air-bastion.conf <<SSH
PubkeyAuthentication yes
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
AllowAgentForwarding no
X11Forwarding no
AllowTcpForwarding local
PermitOpen $PERMIT_OPEN
PermitTunnel no
GatewayPorts no
SSH
  chmod 0644 /etc/ssh/sshd_config.d/00-kyiv-air-bastion.conf
  /usr/sbin/sshd -t
  systemctl try-reload-or-restart ssh.service
}

tailscale_running() {
  tailscale status --json 2>/dev/null | jq -e '.BackendState == "Running"' >/dev/null
}

(( EUID == 0 )) || fail "Run this script as root."

configure_ssh

cat > /etc/sysctl.d/99-tailscale.conf <<EOF
net.ipv4.ip_forward = 1
net.ipv6.conf.all.forwarding = 1
EOF

sysctl -p /etc/sysctl.d/99-tailscale.conf

if ! command -v jq >/dev/null; then
  apt-get update
  apt-get install -y jq
fi

command -v tailscale >/dev/null || curl -fsSL https://tailscale.com/install.sh | sh
systemctl enable --now tailscaled

if ! tailscale_running; then
  key_file=$(mktemp)
  trap 'rm -f "$key_file"' EXIT
  for (( attempt=1; attempt<=KEY_ATTEMPTS; attempt++ )); do
    read_auth_key > "$key_file" && [[ -s "$key_file" ]] && break
    (( attempt < KEY_ATTEMPTS )) || fail "Cannot read secret $AUTH_KEY_SECRET."
    sleep "$KEY_RETRY_SECONDS"
  done
  tailscale up --auth-key="file:$key_file" --hostname="$ROUTER_HOSTNAME" --advertise-tags="tag:$ROUTER_TAG" \
    --advertise-routes="$ADVERTISE_ROUTES" --accept-routes --snat-subnet-routes=false
fi
