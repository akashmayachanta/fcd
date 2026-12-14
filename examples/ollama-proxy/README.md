# ollama-proxy: example Worker

A pass-through Cloudflare Worker that gives the Ollama server a public HTTPS URL. Each request goes through the Worker's `OLLAMA` binding (a Workers VPC service), the tunnel and `cloudflared`, to nginx on the server. nginx checks the API key and proxies to Ollama.

```
client ──HTTPS──► ollama-proxy.<subdomain>.workers.dev
                     │ binding OLLAMA (VPC service)
                     ▼
                  tunnel ─► cloudflared ─► 127.0.0.1:81/ollama/ (nginx, API key) ─► Ollama 127.0.0.1:9779
```

The Worker holds no secrets. Callers send their own nginx API key in the `Authorization` header; nginx returns 401 without a valid one.

## Deploy

Needs the server setup from [docs/setup-linux.md](../../docs/setup-linux.md) done first (wrangler login, `./linux/setup.sh`, the cloudflared service running). From the repository root:

```bash
./examples/ollama-proxy/deploy.sh
```

It writes `wrangler.jsonc` from `wrangler.example.jsonc` with `VPC_SERVICE_ID` from `.env`, then runs `npx wrangler deploy`, which prints the Worker's URL. To bind a different VPC service, pass its ID: `./examples/ollama-proxy/deploy.sh <service-id>`.

The first deploy on an account may ask you to choose a `workers.dev` subdomain.

## Use

```bash
URL=https://ollama-proxy.<subdomain>.workers.dev
KEY=<your nginx API key>

# List models
curl "$URL/api/tags" -H "Authorization: Bearer $KEY"

# Chat (no streaming)
curl "$URL/api/chat" -H "Authorization: Bearer $KEY" -H 'Content-Type: application/json' \
  -d '{"model":"llama3.2","messages":[{"role":"user","content":"Hi"}],"stream":false}'

# OpenAI-compatible endpoint, for tools that expect one
curl "$URL/v1/chat/completions" -H "Authorization: Bearer $KEY" -H 'Content-Type: application/json' \
  -d '{"model":"llama3.2","messages":[{"role":"user","content":"Hi"}]}'
```

Without the key, expect `401`. Streamed replies (`"stream": true`, the Ollama default) stream through the Worker.

## Manage it with wrangler

Run these from this folder (they read `wrangler.jsonc`):

```bash
npx wrangler deployments list      # what's live
npx wrangler tail                  # live request logs
npx wrangler delete                # remove the Worker
```

## Change it

- **Another port or service:** create a VPC service with `./linux/add-service.sh <name> <port>`, add a second entry to `vpc_services` in `wrangler.example.jsonc`, and use that binding in `index.js`.
- **Its own key in front:** to give callers a Worker-level key instead of the nginx one, store it with `npx wrangler secret put CLIENT_KEY`, check it in `index.js`, and send the nginx key from a second secret. nginx stays the last check either way.
