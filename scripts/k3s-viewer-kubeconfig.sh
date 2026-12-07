#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/lib.sh"

need kubectl jq
config_check
usage="usage: $0 [--direct] [hours 1-24, default 8]"
direct=
if [[ ${1:-} == --direct ]]; then direct=1; shift; fi
[[ $# -le 1 && ${1:-} != -* ]] || die "$usage"
hours=${1:-8}
if ! [[ $hours =~ ^[0-9]+$ ]] || (( 10#$hours < 1 || 10#$hours > 24 )); then
  die "hours must be a whole number from 1 to 24: $hours"
fi
hours=$((10#$hours))

prefix=$(cfg .project.name_prefix)
out=$HOME/.kube/$prefix-viewer.yaml
if [[ -n $direct ]]; then
  admin=$HOME/.kube/$prefix-k3s-ts.yaml
  server=https://$(cfg .k3s.api_ip):6443
  [[ -f $admin ]] || die "$admin is missing: set tailscale.enabled and run ./scripts/ansible.sh k3s-cluster.yml"
  hint="is Tailscale connected with subnets on and app.yml applied?"
else
  admin=$HOME/.kube/$prefix-k3s.yaml
  server=https://127.0.0.1:6443
  [[ -f $admin ]] || die "$admin is missing: run ./scripts/ansible.sh k3s-cluster.yml first"
  hint="is ./scripts/k3s-tunnel.sh running and app.yml applied?"
fi

ca=$(kubectl --kubeconfig "$admin" config view --raw --minify -o 'jsonpath={.clusters[0].cluster.certificate-authority-data}')
[[ -n $ca ]] || die "no cluster CA in $admin"
token=$(kubectl --kubeconfig "$admin" -n iss-viewer create token headlamp-viewer --duration "${hours}h") \
  || die "cannot create a token: $hint"
[[ -n $token && $token != *[[:space:]]* ]] || die "kubectl returned an unusable token"

umask 077
tmp=$(mktemp "$HOME/.kube/.$prefix-viewer.XXXXXX")
trap 'rm -f "$tmp"' EXIT
printf '%s\n' \
  'apiVersion: v1' \
  'kind: Config' \
  'clusters:' \
  "  - name: $prefix-k3s" \
  '    cluster:' \
  "      server: $server" \
  "      certificate-authority-data: $ca" \
  'users:' \
  '  - name: headlamp-viewer' \
  '    user:' \
  "      token: $token" \
  'contexts:' \
  "  - name: $prefix-viewer" \
  '    context:' \
  "      cluster: $prefix-k3s" \
  '      user: headlamp-viewer' \
  "current-context: $prefix-viewer" > "$tmp"
chmod 600 "$tmp"
mv "$tmp" "$out"
trap - EXIT
echo "wrote $out (read-only, expires in ${hours}h, at $(date -d "+${hours} hours" '+%Y-%m-%d %H:%M'))"
