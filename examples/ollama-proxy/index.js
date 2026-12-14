// ollama-proxy: a pass-through Worker. Every request to this Worker goes through the
// OLLAMA binding (a Workers VPC service), the tunnel and cloudflared, to nginx on the server,
// which checks the API key in the Authorization header and proxies /ollama/ to Ollama.
//
//   https://ollama-proxy.<subdomain>.workers.dev/api/tags  ->  http://127.0.0.1:81/ollama/api/tags
//
// The Worker holds no secrets: callers send their own nginx API key, and nginx decides.

export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    // The hostname is a placeholder: the binding always goes to the host and port saved on the
    // VPC service. The /ollama prefix is the nginx location that fronts Ollama.
    return env.OLLAMA.fetch(`http://localhost/ollama${url.pathname}${url.search}`, {
      method: req.method,
      headers: req.headers, // includes the caller's Authorization header
      body: req.body,       // streamed through; Ollama's streamed replies stream back the same way
    });
  },
};
