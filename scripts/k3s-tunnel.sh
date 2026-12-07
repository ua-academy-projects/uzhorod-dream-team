#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/lib.sh"

need jq ssh
config_check
[[ $# -le 1 ]] || die "usage: $0 [k3s server key]  (default: the load balancer at k3s.api_ip)"

prefix=$(cfg .project.name_prefix)
bastion=$(cfg '.vms | to_entries[] | select(.value.role == "bastion") | .key')
servers=$(cfg '.vms | to_entries | map(select((.value.role // "server") == "server")) | sort_by(.key) | .[].key')
if [[ $# -eq 0 ]]; then
  ip=$(cfg .k3s.api_ip)
  target="the load balancer"
else
  key=$1
  grep -qx -- "$key" <<< "$servers" || die "$key is not a k3s server; one of: $(tr '
' ' ' <<< "$servers")"
  ip=$(jq -r --arg k "$key" '.vms[$k].ip' < "$CONFIG")
  target=$key
fi

echo "tunnel to $target ($ip); in another shell: KUBECONFIG=~/.kube/$prefix-k3s.yaml kubectl get nodes" >&2
exec ssh -N -L "6443:$ip:6443" "gcp-$prefix-$bastion"
