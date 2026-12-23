#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/lib.sh"

need jq ssh
config_check
[[ $# -le 1 ]] || die "usage: $0 [k3s server key]  (default: the first server; fallback when Tailscale is down)"

prefix=$(cfg .project.name_prefix)
servers=$(cfg '.vms | to_entries | map(select((.value.role // "server") == "server")) | sort_by(.key) | .[].key')
key=${1:-$(first_server)}
grep -qx -- "$key" <<< "$servers" || die "$key is not a k3s server; one of: $(tr '\n' ' ' <<< "$servers")"
ip=$(jq -r --arg k "$key" '.vms[$k].ip' < "$CONFIG")
cloud=$(vm_cloud "$key")
bastion_has "$cloud" ssh || die "the $cloud bastion has ssh: false; use Tailscale (https://$ip:6443) instead"

echo "tunnel to $key ($ip) through the $cloud bastion; in another shell: kubectl --kubeconfig ~/.kube/$prefix-k3s.yaml --server https://127.0.0.1:6443 --tls-server-name $ip get nodes" >&2
exec ssh -N -L "6443:$ip:6443" "$cloud-$prefix-jump-via-jump"
