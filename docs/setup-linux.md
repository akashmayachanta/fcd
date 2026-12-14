# Setup: Cloudflare Tunnel on a Linux server

Runs a Cloudflare Tunnel (`cloudflared`) as a systemd service on an Ubuntu server, so Cloudflare Workers can reach services on that server through **Workers VPC services**. One tunnel carries any number of VPC services, one per local port, and each Worker binds only the services it needs. Everything, wrangler included, runs on the server; no Windows PC is involved.

This is the plain-text version of [setup-linux.html](setup-linux.html), and the Linux counterpart of [setup.md](setup.md) (Windows tray app). Keep the two Linux files in sync.

| Windows | Linux |
|---|---|
| `cloudflared.exe` in this folder | `cloudflared` package from Cloudflare's apt repo |
| `cloudflare\setup.ps1`, `cloudflare\status.ps1` | `linux/setup.sh`, `linux/status.sh` (same `.env`) |
| Tray app restarts `cloudflared` if it dies | systemd, `Restart=always` |
| **Start at login** | `systemctl enable`: starts at boot, no login needed |
| `TUNNEL_TOKEN` in `.env` | `TUNNEL_TOKEN` in `/etc/default/cloudflared`, mode 600, never in `.env` |
| Tray status dot | `systemctl status cloudflared`, `/ready` on the metrics port |
| `cloudflared.log`, rotated at 5 MB | journald: `journalctl -u cloudflared` |

## Rules for agents

- **Shell:** bash on the server, from the repository root. Steps 2, 6 and 7 need `sudo`.
- **Steps that need the user:** step 4 (`wrangler login` needs a browser) and step 7 (copying the tunnel token from the dashboard).
- **Secrets:** `TUNNEL_TOKEN` is a secret. Never print it, log it, or commit it. It lives only in `/etc/default/cloudflared` (mode 600). `.env` holds only IDs and names.
- **Cloudflare changes:** steps 5, 9 and 10 create resources in the user's Cloudflare account. Confirm with the user first.
- **Re-running is safe:** `linux/setup.sh` skips anything whose ID is already in `.env`; `linux/install-service.sh` never overwrites `/etc/default/cloudflared`.

## Steps at a glance

| # | Step | Command | Who |
|---|------|---------|-----|
| 1 | Get the files | `git clone`, `cd fcd` | agent |
| 2 | Install Node.js (for wrangler) | `apt-get install nodejs` | agent, sudo |
| 3 | Create `.env` | `cp .env.example .env`, then edit | agent, values from user |
| 4 | Log in to wrangler | `npx wrangler login` | **user** (browser) |
| 5 | Create tunnel and VPC service | `./linux/setup.sh` | agent, after confirming |
| 6 | Install cloudflared | `apt-get install cloudflared` | agent, sudo |
| 7 | Install the service, add the token | `sudo ./linux/install-service.sh` | agent, then **user** pastes token |
| 8 | Verify | `./linux/status.sh` | agent |
| 9 | Connect a Worker | `./examples/ollama-proxy/deploy.sh` | agent, after confirming |
| 10 | More ports, more Workers | `./linux/add-service.sh <name> <port>` | agent, after confirming |

## Example: the RTX 4070 Ti server

| Local service | Listens on | VPC service target | Notes |
|---|---|---|---|
| Ollama | `127.0.0.1:9779` | **not exposed directly** | No auth of its own. |
| nginx → Ollama (`/ollama/`) | `0.0.0.0:81` | `127.0.0.1:81` | nginx checks the API key in the `Authorization` header. |

Point VPC services at the port that enforces authentication (nginx on 81), not at the raw backend (Ollama on 9779). Anything a VPC service points at is usable by any Worker that binds it.

## 1. Get the files

```bash
git clone https://github.com/akashmayachanta/fcd.git
cd fcd
```

Every later command runs from this folder.

## 2. Install Node.js

Wrangler (Cloudflare's CLI) runs through `npx` and needs Node.js 18 or newer. Install the current LTS from NodeSource:

```bash
curl -fsSL https://deb.nodesource.com/setup_lts.x | sudo -E bash -
sudo apt-get install -y nodejs
node --version && npx --version
```

The scripts run `npx --yes wrangler@4`, so wrangler itself needs no install.

## 3. Create .env

```bash
cp .env.example .env
nano .env
```

`.env` is shared with the Windows scripts; on Linux only these keys matter:

| Key | Set now | Meaning |
|-----|---------|---------|
| `TUNNEL_NAME` | **yes** | Tunnel name, one per machine, e.g. `gpu-4070ti`. |
| `VPC_SERVICE_NAME` | **yes** | First VPC service, e.g. `ollama`. |
| `VPC_SERVICE_HOSTNAME` | **yes** | `127.0.0.1` (not `localhost`, which can resolve to IPv6 `::1` first). |
| `VPC_SERVICE_HTTP_PORT` | **yes** | The local port, e.g. `81`. |
| `CLOUDFLARE_ACCOUNT_ID` | no | Filled in by `setup.sh` from the wrangler login. |
| `TUNNEL_ID`, `VPC_SERVICE_ID` | no | Filled in by `setup.sh`. Set `TUNNEL_ID` yourself to reuse an existing tunnel. |
| `TUNNEL_TOKEN` | **leave empty** | On Linux the token goes in `/etc/default/cloudflared` (step 7). |

The tray-app keys (`APP_NAME`, `APP_PUBLISHER`, `TUNNEL_PROTOCOL`, `METRICS_PORT`) are ignored on Linux; the service's equivalents are in `/etc/default/cloudflared`.

## 4. Log in to wrangler (user)

The server has no browser, so the login needs one hop:

**Option A: browser login over SSH.** Wrangler sends the browser back to `localhost:8976` on the server after you approve, so forward that port from your laptop first:

```bash
# on your laptop
ssh -L 8976:localhost:8976 gpuroot@<server-ip>

# then, in that SSH session, on the server
cd fcd
npx wrangler login --browser=false     # open the printed URL in your laptop's browser
npx wrangler whoami
```

**Option B: API token (no browser).** In the dashboard: My Profile → API Tokens → Create Token, with **Account → Cloudflare Tunnel → Edit** and the Workers VPC edit permission. Then, for the session:

```bash
export CLOUDFLARE_API_TOKEN=<token>      # don't put it in .env or shell history files
npx wrangler whoami
```

"Not logged in" or "auth token has expired" from any later step means: repeat this step.

## 5. Create the tunnel and VPC service

```bash
./linux/setup.sh
```

The script:

1. checks the wrangler login and writes `CLOUDFLARE_ACCOUNT_ID` to `.env`;
2. creates the tunnel `TUNNEL_NAME` (or reuses one with that name) and writes `TUNNEL_ID`;
3. creates a VPC service pointing at `http://VPC_SERVICE_HOSTNAME:VPC_SERVICE_HTTP_PORT` through the tunnel and writes `VPC_SERVICE_ID`.

Equivalent wrangler commands:

```bash
npx wrangler tunnel create gpu-4070ti
npx wrangler vpc service create ollama --type http --tunnel-id <TUNNEL_ID> --ipv4 127.0.0.1 --http-port 81
```

`wrangler tunnel` is experimental. If it fails, create the tunnel in the dashboard (Zero Trust → Networks → Tunnels → Create a tunnel → Cloudflared), put its ID in `TUNNEL_ID`, and run the script again.

**One tunnel per machine.** Don't reuse another machine's tunnel: connectors on one tunnel share its traffic, so a request for `127.0.0.1:81` could land on the other machine.

## 6. Install cloudflared

From Cloudflare's apt repository, so `apt upgrade` keeps it current:

```bash
sudo mkdir -p --mode=0755 /usr/share/keyrings
curl -fsSL https://pkg.cloudflare.com/cloudflare-main.gpg | sudo tee /usr/share/keyrings/cloudflare-main.gpg >/dev/null
echo 'deb [signed-by=/usr/share/keyrings/cloudflare-main.gpg] https://pkg.cloudflare.com/cloudflared any main' | sudo tee /etc/apt/sources.list.d/cloudflared.list
sudo apt-get update && sudo apt-get install -y cloudflared
cloudflared --version
```

## 7. Install the service and add the token

```bash
sudo ./linux/install-service.sh
```

It installs [`linux/cloudflared.service`](../linux/cloudflared.service) to `/etc/systemd/system/`, creates `/etc/default/cloudflared` from [`linux/cloudflared.env.example`](../linux/cloudflared.env.example) (mode 600, never overwritten once it exists), and enables the service at boot.

Then the user copies the token from [Cloudflare Zero Trust](https://one.dash.cloudflare.com) → **Networks** → **Tunnels** → the tunnel → **Configure** (the long string after `--token`), and pastes it:

```bash
sudo nano /etc/default/cloudflared       # TUNNEL_TOKEN=...
sudo systemctl restart cloudflared
```

| Key in `/etc/default/cloudflared` | Meaning |
|-----|---------|
| `TUNNEL_TOKEN` | Secret connector token. |
| `TUNNEL_METRICS` | Local status endpoint, default `127.0.0.1:20251`. Keep it on `127.0.0.1`. |
| `TUNNEL_TRANSPORT_PROTOCOL` | `http2` (works through most firewalls) or `quic`. |
| `TUNNEL_LOGLEVEL` | `info`; `debug` while troubleshooting. |

cloudflared reads these variables in place of the `--token`, `--metrics`, `--protocol` and `--loglevel` flags, so the token never appears in the process list or the unit file. That's also why this setup doesn't use `cloudflared service install <token>`, which writes the token into the unit.

The unit runs `cloudflared --no-autoupdate tunnel run` as an unprivileged dynamic user and restarts it 5 s after any exit. After changing `/etc/default/cloudflared`: `sudo systemctl restart cloudflared`.

Anyone with the token can run the tunnel. If it leaks, rotate it from the tunnel's page in the dashboard.

## 8. Verify

```bash
./linux/status.sh                  # local service state, /ready, tunnel and VPC services in Cloudflare

systemctl status cloudflared
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:20251/ready             # 200 = connected
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:81/ollama/api/tags      # 401 without a key
journalctl -u cloudflared -f
```

In the dashboard, the tunnel shows as **Healthy** under Zero Trust → Networks → Tunnels.

## 9. Connect a Worker

The tunnel has no public URL. It is reached only by Workers that bind one of its VPC services; the Worker is what gets a public HTTPS URL.

### Quick start: the ollama-proxy example

[`examples/ollama-proxy`](../examples/ollama-proxy/README.md) is a pass-through Worker: `https://ollama-proxy.<subdomain>.workers.dev/<path>` → `http://127.0.0.1:81/ollama/<path>`. It holds no secrets; callers send their nginx API key. Deploy it with wrangler, using `VPC_SERVICE_ID` from `.env`:

```bash
./examples/ollama-proxy/deploy.sh
```

Then, from anywhere:

```bash
curl https://ollama-proxy.<subdomain>.workers.dev/api/tags -H "Authorization: Bearer <nginx API key>"
```

Expect the model list; without the key, `401` from nginx. The first deploy on an account may ask you to pick a `workers.dev` subdomain.

### Your own Worker

In the Worker's project, bind the VPC service in `wrangler.jsonc`:

```jsonc
{
  "vpc_services": [
    { "binding": "OLLAMA", "service_id": "<VPC_SERVICE_ID>" }
  ]
}
```

Call it through the binding. The hostname in the URL is a placeholder: the request goes through the tunnel to the host and port saved on the VPC service.

```js
const res = await env.OLLAMA.fetch("http://localhost/ollama/api/chat", {
  method: "POST",
  headers: {
    "Content-Type": "application/json",
    Authorization: `Bearer ${env.OLLAMA_API_KEY}`,
  },
  body: JSON.stringify({ model: "llama3.2", messages: [{ role: "user", content: "Hi" }], stream: false }),
});
```

Store the key as a Worker secret, never in `wrangler.jsonc`, then deploy:

```bash
npx wrangler secret put OLLAMA_API_KEY
npx wrangler deploy
```

The `Authorization` value must match what nginx's `map $http_authorization $client_name` expects.

### Other ways in

| Way | What you get | Needs |
|---|---|---|
| Public hostname on the tunnel (Zero Trust → Tunnels → tunnel → Public hostnames) | `https://ollama.example.com` → `127.0.0.1:81` | A domain on Cloudflare; put Cloudflare Access in front. |
| Private network with WARP (add the server's IP range as a tunnel route) | Reach `10.10.64.139:81` from your laptop | WARP on each device, enrolled in your Zero Trust organization. |
| `cloudflared tunnel --url http://127.0.0.1:81` | Temporary random `*.trycloudflare.com` URL | Nothing. For tests only: anyone with the URL reaches nginx. |

## 10. Different Workers, different ports

One tunnel, many VPC services. Each VPC service is one fixed `host:port` behind the tunnel; each Worker binds only the services it should reach.

```
Worker "chat-api"  ──binding OLLAMA──►  VPC service "ollama"   ──┐
                                                                  ├─► tunnel ─► cloudflared ─► 127.0.0.1:81   (nginx → Ollama)
Worker "image-api" ──binding COMFYUI─►  VPC service "comfyui"  ──┘                         ─► 127.0.0.1:8188 (ComfyUI)
```

### Add a port

1. Make sure the service listens where `cloudflared` can reach it. `127.0.0.1:<port>` is enough; it needn't be open on the LAN.
2. Create a VPC service for it on this machine's tunnel:

   ```bash
   ./linux/add-service.sh comfyui 8188
   ```

   It prints the service ID and the binding line for the Worker.
3. Bind it in the Worker that needs it, and deploy that Worker. A Worker can bind several:

   ```jsonc
   "vpc_services": [
     { "binding": "OLLAMA",  "service_id": "<ollama id>" },
     { "binding": "COMFYUI", "service_id": "<comfyui id>" }
   ]
   ```

Nothing changes on the server: no new tunnel, no `cloudflared` restart, no config edit.

### Keep a record

| VPC service | ID | Target | Auth in front | Bound by Workers |
|---|---|---|---|---|
| `ollama` | `<id>` | `127.0.0.1:81` | nginx API key | `chat-api` |

### Manage them

```bash
npx wrangler vpc service list
npx wrangler vpc service get <VPC_SERVICE_ID>
npx wrangler vpc service update --help     # change host or port
npx wrangler vpc service delete <VPC_SERVICE_ID>
```

### Security notes

- **A binding is the only path in.** A Worker reaches exactly the `host:port` of the services it binds; it can't pick another port. The server needs no inbound firewall rule; `cloudflared` only makes outbound connections.
- **Bindings aren't access control between Workers.** Anyone who can deploy Workers in the account can bind any VPC service in it. Give each exposed port its own authentication (for example an nginx `location` with an API key, a separate key per Worker so you can revoke one), and point VPC services at the authenticated port, never at the raw backend.
- **A VPC service can point beyond this server.** `./linux/add-service.sh other 9779 10.10.64.23` would reach another LAN machine through this tunnel. Only create such services on purpose.

## Troubleshooting

| Symptom | Cause and fix |
|---------|---------------|
| `npx not found` | Step 2. |
| ".env not found" | Step 3: `.env` must be in the repository root. |
| "Not logged in" / "auth token has expired" | Step 4. |
| Browser login never completes | The `ssh -L 8976:localhost:8976` forward isn't active, or you opened the URL on a machine without it. Or use option B. |
| Service keeps restarting; log says authentication failed | Bad or rotated `TUNNEL_TOKEN` in `/etc/default/cloudflared`. Paste it again, `sudo systemctl restart cloudflared`. |
| `/ready` returns 503 | Not connected yet, or the protocol is blocked. Read `journalctl -u cloudflared -n 50`; try `TUNNEL_TRANSPORT_PROTOCOL=quic` (or back to `http2`). |
| `/ready` connection refused | Service not running, or `TUNNEL_METRICS` is a different port. |
| Worker gets errors from the binding | Check the target answers locally (step 8), the tunnel is ready, and `service_id` is the right VPC service. |
| Worker gets 401 | The `Authorization` header doesn't match nginx's key map, or the Worker secret isn't set. |
| Requests sometimes hit another machine | Two machines run the same tunnel token. Give each machine its own tunnel. |

## Files

| File | Purpose |
|------|---------|
| `linux/env.sh` | Shared helpers: reads and writes `.env`, wraps `npx wrangler`. |
| `linux/setup.sh` | Creates the tunnel and the first VPC service. Re-runnable. |
| `linux/add-service.sh` | Adds a VPC service for another port on the same tunnel. |
| `linux/status.sh` | Local service state, then the tunnel and VPC services as Cloudflare sees them. |
| `linux/install-service.sh` | Installs the systemd unit and `/etc/default/cloudflared`. Run with sudo. |
| `linux/cloudflared.service` | systemd unit: runs `cloudflared tunnel run`, restarts it, starts at boot. |
| `linux/cloudflared.env.example` | Template for `/etc/default/cloudflared`. |
| `examples/ollama-proxy/` | Example pass-through Worker, deployed with `deploy.sh`. |
| `docs/setup-linux.html` | This guide, for a browser. |
| `docs/setup-linux.md` | This guide. |
