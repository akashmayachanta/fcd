#!/usr/bin/env bash
# Deploys the ollama-proxy Worker with wrangler, bound to a Workers VPC service.
# Writes wrangler.jsonc from wrangler.example.jsonc, then runs `wrangler deploy`.
#
#   ./examples/ollama-proxy/deploy.sh                 # uses VPC_SERVICE_ID from the repo's .env
#   ./examples/ollama-proxy/deploy.sh <service-id>    # or a specific VPC service
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
env_file="$here/../../.env"

service_id="${1:-}"
if [[ -z "$service_id" && -f "$env_file" ]]; then
    service_id="$(sed -nE 's/^[[:space:]]*VPC_SERVICE_ID[[:space:]]*=[[:space:]]*"?([^"[:space:]]*)"?[[:space:]]*$/\1/p' "$env_file" | tail -n 1)"
fi
if [[ ! "$service_id" =~ ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$ ]]; then
    echo "No VPC service ID. Run ./linux/setup.sh first, or pass one: $0 <service-id>" >&2
    echo "List them with: npx wrangler vpc service list" >&2
    exit 1
fi
command -v npx >/dev/null || { echo 'npx not found. Install Node.js first (docs/setup-linux.md, step 2).' >&2; exit 1; }

sed "s/__VPC_SERVICE_ID__/$service_id/" "$here/wrangler.example.jsonc" > "$here/wrangler.jsonc"
echo "wrangler.jsonc: OLLAMA -> VPC service $service_id"

cd "$here"
npx --yes wrangler@4 deploy
