# Shared helpers for the Linux scripts. Source it: . "$(dirname "$0")/env.sh"
# Reads ../.env, exports CLOUDFLARE_ACCOUNT_ID for wrangler, and wraps `npx wrangler`.
# Bash counterpart of cloudflare/env.ps1.

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_FILE="$ROOT/.env"
if [[ ! -f "$ENV_FILE" ]]; then
    echo ".env not found in $ROOT. Copy .env.example to .env first." >&2
    exit 1
fi

# Prints the value of KEY in .env (last one wins), without surrounding quotes or spaces.
env_get() {
    sed -nE "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*\"?([^\"]*)\"?[[:space:]]*$/\1/p" "$ENV_FILE" | tail -n 1
}

# Sets KEY=value in .env, keeping every other line (and its comments) as it is.
env_set() {
    local key="$1" value="$2"
    if grep -qE "^[[:space:]]*$key[[:space:]]*=" "$ENV_FILE"; then
        sed -i -E "s|^[[:space:]]*$key[[:space:]]*=.*|$key=$value|" "$ENV_FILE"
    else
        printf '%s=%s\n' "$key" "$value" >> "$ENV_FILE"
    fi
    echo "  .env: $key=$value"
}

# Runs wrangler (pinned to major version 4) and prints its output; exits on failure.
wrangler() {
    local out
    if ! out="$(npx --yes wrangler@4 "$@" 2>&1)"; then
        echo "$out" >&2
        echo "wrangler $* failed" >&2
        exit 1
    fi
    printf '%s\n' "$out"
}

uuids() { grep -oE '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'; }

# --ipv4 / --ipv6 for an IP address, --hostname for anything else.
host_flag() {
    if [[ "$1" =~ ^[0-9]{1,3}(\.[0-9]{1,3}){3}$ ]]; then echo --ipv4
    elif [[ "$1" == *:* ]]; then echo --ipv6
    else echo --hostname
    fi
}

if ! command -v npx >/dev/null; then
    echo "npx not found. Install Node.js first (docs/setup-linux.md, step 2)." >&2
    exit 1
fi

account="$(env_get CLOUDFLARE_ACCOUNT_ID)"
if [[ -n "$account" ]]; then export CLOUDFLARE_ACCOUNT_ID="$account"; fi
