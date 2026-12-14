#!/usr/bin/env bash
# Shows the local cloudflared service, then the tunnel and VPC services as Cloudflare sees them.
# Bash counterpart of cloudflare/status.ps1.
#
#   ./linux/status.sh
set -euo pipefail
. "$(dirname "$0")/env.sh"

echo '=== Local'
systemctl is-active cloudflared || true
metrics="$(sed -nE 's/^[[:space:]]*TUNNEL_METRICS[[:space:]]*=[[:space:]]*(.*)$/\1/p' /etc/default/cloudflared 2>/dev/null || true)"
metrics="${metrics:-127.0.0.1:20251}"
echo "ready: $(curl -s -o /dev/null -w '%{http_code}' "http://$metrics/ready" || echo 'no answer')  (http://$metrics/ready, 200 = connected)"

tunnel="$(env_get TUNNEL_ID)"; tunnel="${tunnel:-$(env_get TUNNEL_NAME)}"
echo "=== Tunnel $tunnel"
wrangler tunnel info "$tunnel"

echo '=== VPC services'
wrangler vpc service list
