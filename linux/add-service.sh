#!/usr/bin/env bash
# Adds a Workers VPC service for another local port, on the tunnel in .env (TUNNEL_ID).
# Use one per port; bind each in the Worker(s) that should reach it. No change on this machine.
#
#   ./linux/add-service.sh <name> <port> [host]      host defaults to 127.0.0.1
#   ./linux/add-service.sh comfyui 8188
set -euo pipefail
. "$(dirname "$0")/env.sh"

if [[ $# -lt 2 ]]; then
    echo "Usage: $0 <name> <port> [host]" >&2; exit 1
fi
name="$1"; port="$2"; host="${3:-127.0.0.1}"
tunnel_id="$(env_get TUNNEL_ID)"
[[ -n "$tunnel_id" ]] || { echo 'TUNNEL_ID is empty in .env. Run ./linux/setup.sh first.' >&2; exit 1; }

if wrangler vpc service list | grep -qw -- "$name"; then
    echo "A VPC service named $name already exists:" >&2
    wrangler vpc service list >&2
    exit 1
fi

echo "VPC service: creating $name -> http://$host:$port via tunnel $tunnel_id"
out="$(wrangler vpc service create "$name" --type http --tunnel-id "$tunnel_id" "$(host_flag "$host")" "$host" --http-port "$port")"
echo "$out"
service_id="$(uuids <<<"$out" | grep -v -- "$tunnel_id" | head -n 1)"

echo
echo "Bind it in the Worker's wrangler config:"
echo "  { \"binding\": \"$(tr '[:lower:]-' '[:upper:]_' <<<"$name")\", \"service_id\": \"${service_id:-<id above>}\" }"
echo "Record it in the services table in docs/setup-linux.md."
