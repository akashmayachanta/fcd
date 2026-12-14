#!/usr/bin/env bash
# Installs cloudflared as a systemd service: the unit file, and /etc/default/cloudflared for its
# settings (created from the template if missing, mode 600). Starts it once TUNNEL_TOKEN is set.
# Re-runnable: it never overwrites an existing /etc/default/cloudflared.
#
#   sudo ./linux/install-service.sh
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "Run with sudo: sudo $0" >&2; exit 1; }
here="$(cd "$(dirname "$0")" && pwd)"

command -v cloudflared >/dev/null || { echo 'cloudflared not installed (docs/setup-linux.md, step 6).' >&2; exit 1; }

install -m 644 "$here/cloudflared.service" /etc/systemd/system/cloudflared.service
echo 'Installed /etc/systemd/system/cloudflared.service'

if [[ -f /etc/default/cloudflared ]]; then
    echo 'Keeping existing /etc/default/cloudflared'
else
    install -m 600 "$here/cloudflared.env.example" /etc/default/cloudflared
    echo 'Created /etc/default/cloudflared (mode 600)'
fi
chmod 600 /etc/default/cloudflared

systemctl daemon-reload
systemctl enable cloudflared >/dev/null 2>&1
echo 'Enabled at boot.'

if grep -qE '^[[:space:]]*TUNNEL_TOKEN[[:space:]]*=[[:space:]]*[^[:space:]]+' /etc/default/cloudflared; then
    systemctl restart cloudflared
    echo 'Started. Check: systemctl status cloudflared'
else
    echo
    echo 'Next: paste the tunnel token, then start it:'
    echo '  sudo nano /etc/default/cloudflared       # TUNNEL_TOKEN=...'
    echo '  sudo systemctl restart cloudflared'
fi
