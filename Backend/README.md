# Bernard gateway

Run `./Backend/start` from the project root. It uses [uv](https://docs.astral.sh/uv/getting-started/installation/) and the locked Python dependencies. The first run creates a private `Backend/.env` with a random pairing token. Keep the terminal running. Stop with Control-C.

## Connect an iPhone

1. On the Mac, open `Backend/.env` locally. Keep the default `BERNARD_MODE=mock` for the first test.
2. Choose the server URL below. Keep the Mac awake.
3. In Bernard settings, enter that URL with no path. Copy **only** the value after `BERNARD_TOKEN=` to the pairing field. Save, disable the app’s local demo mode and check usage.
4. Try Proofread with sample text. The mock server returns a fixed example prefixed with `[Mock]`. It processes the submitted body on your Mac and makes no OpenAI calls. Realtime requires a live server.
5. For real results, keep a [project API key](https://platform.openai.com/api-keys) on the server. Edit `Backend/.env` to set `OPENAI_API_KEY` and `BERNARD_MODE=live`. Check your spending limits and restart `./Backend/start`. Live calls incur API charges. Environment variables set in the shell take precedence over the file.

### Choose a server URL

- **Simulator on this Mac** — Use `http://127.0.0.1:8000`. Loopback HTTP is limited to development.
- **Private HTTPS with Tailscale** — Sign in on both the Mac and iPhone to the same private tailnet, restrict access to your devices, then run `tailscale serve 8000` in a second terminal. Follow any HTTPS setup prompt and use the printed `https://…ts.net` address. Keep both terminals open. Control-C stops this foreground proxy. [Serve](https://tailscale.com/docs/features/tailscale-serve) shares within your tailnet. Avoid public Funnel.
- **Direct HTTPS on a trusted LAN** — Use a DNS name that resolves to the Mac’s LAN IP from the iPhone and a matching certificate trusted by iOS. Set `BERNARD_HOST` to the Mac’s LAN IP and set `BERNARD_TLS_CERT` and `BERNARD_TLS_KEY` to absolute PEM paths for the full certificate chain and private key. Restart and enter `https://your-hostname:8000`. Limit firewall access to the phone. Never disable certificate verification.

For a Pi or cloud VM, install uv and copy only the source files, `.env.example`, `start`, `pyproject.toml`, and `uv.lock`. Run under an unprivileged account with a persistent writable directory, fresh credentials, and a private HTTPS endpoint. The gateway is designed for one owner and one process. Keep proxy access logs, body logging, disk buffering and caching off. Do not expose port 8000 publicly.

## Privacy and limits

- Anyone with the pairing token can use the gateway. Keep it secret. To rotate, generate a new random value locally with `openssl rand -hex 32`, replace `BERNARD_TOKEN`, restart and pair again. Keep the file at mode 0600. Never commit or share `.env`, private keys, request bodies or headers.
- All routes require bearer authentication. POST bodies use JSON with a fixed length up to 7 MiB. Send up to 16,000 source characters, 8,000 question characters, 4,000 each for style and instructions, one JPEG up to 3 MiB and optionally 60 seconds of Base64 mono PCM at 16 kHz with 16-bit signed little-endian samples. Audio requires an ask request with gpt-6.3-astra. The gateway times out OpenAI calls after 48 seconds and limits authenticated traffic to `BERNARD_RPM` requests per minute (default 30).
- `POST /ask` sends the requested text and optional image or audio to [Responses](https://developers.openai.com/api/docs/guides/images-vision) with `store=false`. Screenshots are untrusted input. Only Fact-check enables [web search](https://developers.openai.com/api/docs/guides/tools-web-search), which can send derived queries to search providers. Avoid sensitive material. The server keeps request contents in memory only. [OpenAI’s data controls](https://developers.openai.com/api/docs/guides/your-data) still apply.
- `POST /realtime` issues a [short-lived client secret](https://developers.openai.com/api/reference/resources/realtime/subresources/client_secrets/methods/create). Audio and shared frames travel from the phone directly to OpenAI. A secret can start sessions for 60 seconds. Active sessions can continue beyond expiry. Prefer [GPT-Realtime-2.1](https://developers.openai.com/api/docs/models/gpt-realtime-2.1).
- `GET /usage` reports today’s UTC request count, estimated dollars, daily limit and mock flag. SQLite stores only daily aggregate counters. Counts include mock requests at zero cost, attempts sent to OpenAI and issued secrets. They exclude usage checks.
- `BERNARD_DAILY_USD` defaults to $5. A request is rejected if its estimated reservation would exceed the remaining budget. Successful Responses calls replace the reservation with estimates from returned tokens and search calls. Rates use standard [GPT-5.4 mini](https://developers.openai.com/api/docs/models/gpt-5.4-mini), [GPT-5.4](https://developers.openai.com/api/docs/models/gpt-5.4) [GPT-6.3 Astra](https://developers.openai.com/api/docs/models/gpt-6.3-astra) and [search pricing](https://developers.openai.com/api/docs/pricing) without cache discounts. Uncertain outcomes such as timeouts retain their reservation. Failed upstream 4xx calls release theirs.
- **Actual billing can exceed the estimate.** The server cannot meter or terminate direct voice sessions. Each issued secret reserves `BERNARD_VOICE_USD` ($1 by default) regardless of duration or use. Adjust this allowance for your sessions. Check [OpenAI Usage](https://platform.openai.com/usage) for actual charges.

## Offline verification

From `Backend/`, run `uv run --locked pytest -q` and `uv run --locked ruff check .`. The suite uses a temporary SQLite database and a simulated OpenAI HTTP transport. It does not read your credentials.
