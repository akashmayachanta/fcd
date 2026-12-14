#!/usr/bin/env bash
# Creates the Cloudflare side with wrangler: the tunnel, then the Workers VPC service that routes
# through it. Safe to re-run: anything whose ID is already in .env is skipped.
# Needs Node.js (for npx) and a wrangler login. Bash counterpart of cloudflare/setup.ps1.
#
#   ./linux/setup.sh
set -euo pipefail
. "$(dirname "$0")/env.sh"

echo 'Checking wrangler login...'
who="$(wrangler whoami)"
if grep -qiE 'not (logged|authenticated)' <<<"$who"; then
    echo 'Not logged in. Run: npx wrangler login' >&2; exit 1
fi
if [[ -z "$(env_get CLOUDFLARE_ACCOUNT_ID)" ]]; then
    acct="$(grep -oE '\b[0-9a-f]{32}\b' <<<"$who" | head -n 1 || true)"
    if [[ -n "$acct" ]]; then env_set CLOUDFLARE_ACCOUNT_ID "$acct"; export CLOUDFLARE_ACCOUNT_ID="$acct"; fi
fi

# 1. Tunnel
tunnel_name="$(env_get TUNNEL_NAME)"
[[ -n "$tunnel_name" ]] || { echo 'TUNNEL_NAME is empty in .env' >&2; exit 1; }
tunnel_id="$(env_get TUNNEL_ID)"
if [[ -n "$tunnel_id" ]]; then
    echo "Tunnel: using $tunnel_name ($tunnel_id) from .env"
else
    if wrangler tunnel list | grep -qw -- "$tunnel_name"; then
        echo "Tunnel: $tunnel_name already exists, reading its ID"
        out="$(wrangler tunnel info "$tunnel_name")"
    else
        echo "Tunnel: creating $tunnel_name"
        out="$(wrangler tunnel create "$tunnel_name")"
    fi
    echo "$out"
    tunnel_id="$(uuids <<<"$out" | head -n 1)"
    [[ -n "$tunnel_id" ]] || { echo 'Could not find the tunnel ID above; put it in .env as TUNNEL_ID.' >&2; exit 1; }
    env_set TUNNEL_ID "$tunnel_id"
fi

# 2. Workers VPC service: lets a Worker call VPC_SERVICE_HOSTNAME:VPC_SERVICE_HTTP_PORT on this machine.
if [[ -n "$(env_get VPC_SERVICE_ID)" ]]; then
    echo "VPC service: using $(env_get VPC_SERVICE_ID) from .env"
else
    name="$(env_get VPC_SERVICE_NAME)"; host="$(env_get VPC_SERVICE_HOSTNAME)"; port="$(env_get VPC_SERVICE_HTTP_PORT)"
    if [[ -z "$name" || -z "$host" || -z "$port" ]]; then
        echo 'Set VPC_SERVICE_NAME, VPC_SERVICE_HOSTNAME and VPC_SERVICE_HTTP_PORT in .env' >&2; exit 1
    fi
    echo "VPC service: creating $name -> http://$host:$port via tunnel $tunnel_id"
    out="$(wrangler vpc service create "$name" --type http --tunnel-id "$tunnel_id" "$(host_flag "$host")" "$host" --http-port "$port")"
    echo "$out"
    service_id="$(uuids <<<"$out" | grep -v -- "$tunnel_id" | head -n 1)"
    [[ -n "$service_id" ]] || { echo 'Could not find the service ID above; put it in .env as VPC_SERVICE_ID.' >&2; exit 1; }
    env_set VPC_SERVICE_ID "$service_id"
fi

echo
echo 'Done. Next:'
echo "  - Copy the tunnel token: Zero Trust > Networks > Tunnels > $tunnel_name > Configure (the string after --token)."
echo '    It goes in /etc/default/cloudflared (sudo ./linux/install-service.sh), not in .env.'
echo "  - In the Worker's wrangler config, bind the VPC service:"
echo "      \"vpc_services\": [{ \"binding\": \"TASKS\", \"service_id\": \"$(env_get VPC_SERVICE_ID)\" }]"
echo '  - More ports: ./linux/add-service.sh <name> <port>'
