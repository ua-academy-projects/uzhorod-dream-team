set -euo pipefail

cd "$(git rev-parse --show-toplevel)" 

config=infra/config.json
prefix=$(jq -r .prefix "${config}")
minutes=$(jq -r .ssh.key_ttl_minutes "${config}")
port=$(jq -r .k3s.api_local_port "${config}")

if (exec 3<>"/dev/tcp/127.0.0.1/${port}") 2>/dev/null; then
  echo "Port ${port} is taken already: a tunnel is open (or something else listens there)." >&2
  exit 1
fi

nohup timeout "${minutes}m" ssh "${prefix}-k3s-api" >/dev/null 2>&1 &

for _ in $(seq 20); do               
  if (exec 3<>"/dev/tcp/127.0.0.1/${port}") 2>/dev/null; then
    echo "Tunnel open: https://127.0.0.1:${port} -> the k3s API, for ${minutes} minutes."
    echo "  export KUBECONFIG=~/.kube/${prefix}.yaml"
    exit 0
  fi
  sleep 0.5
done

echo "No tunnel: try ssh ${prefix}-k3s-api to see why (the key of the run may have expired: run a playbook)." >&2
exit 1