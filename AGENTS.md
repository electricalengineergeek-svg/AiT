# AiT repository guide

## Project overview

AiT is a Ukrainian-language static website for the Automotive and Tractor Engineering department, published through GitHub Pages and used as a Telegram Mini App. It has no frontend framework, package manifest, bundler, or declared automated test suite.

## Repository map

- `app/` — static Mini App pages and shared browser code.
  - `index.html`, `main.js`, `styles.css`, `config.js` — home page, shared Telegram Web App helpers, styles, and public telemetry endpoint configuration.
  - `ev-vs-ice/` — vehicle total-cost-of-ownership calculator.
  - `gbo/` — LPG installation payback calculator with maintenance scenarios and an SVG chart.
  - `flappy-car/` — Canvas game, local high score, and remote leaderboard integration.
- `worker/src/index.js` — Cloudflare Worker for Telegram `init_data` verification, launch tracking, game scores/rankings, and optional first-place announcements.
- `worker/wrangler.toml` — Worker deployment settings and non-secret runtime variables. Keep credentials in Worker secrets, not in this file.
- `py/` — local Telegram utilities and the tracked relay-bot source, dependencies, Dockerfile, and focused tests. Keep credentials and unrelated local utilities ignored.
- `img/` — logos and social-preview artwork used by the pages and campaign materials.
- `PRIVACY_POLICY.md` — user-facing privacy policy.
- `README.md` — deployment and operations notes.
- `prompt.md`, `todolist.md` — planning/legacy notes, not authoritative implementation documentation.

## Architecture and data flow

- Pages are plain HTML, CSS, and browser JavaScript; scripts are loaded directly by each page, and shared functions are global rather than module exports.
- The browser sends Telegram `init_data` to the configured Worker. The Worker verifies the signature using its Telegram bot token before writing launch data or scores to Supabase.
- Game score submission and leaderboard summary use `/game-scores/submit` and `/game-scores/summary`. Launch tracking uses `/` (or `/launch`).
- Supabase schema/function setup is documented in `README.md`; Worker secrets are configured separately with Wrangler.
- The calculators run in the browser and persist inputs with `localStorage`; they do not depend on the Worker.

## Oracle VM deployment snapshot (2026-12-07)

The Oracle VM runs Ubuntu 24.04.4 LTS. The application workloads below run in Docker; this is a read-only inventory snapshot, so verify live state before operational changes.

- `ait-relay-bot` is the AiT message-to-admin relay, built from `relay-bot` and configured to restart unless stopped. Its deployment directory is `/home/ubuntu/relay-bot/`; the `.env` file there contains secrets and must not be read into documentation or copied into the repository. Relay logs should use Docker rotation (`max-size=20m`, `max-file=5`). See the Oracle VM section in `README.md` for deployment steps.
- Two stopped relay rollback containers remain: `ait-relay-bot-pre-diagnostics-20261207` and `ait-relay-bot-pre-httpx-logging-20261207`. Review log retention before removing them, and refresh credentials before restarting either one.
- `telegram-dissertation-collector` is a separate Telegram chat collector, running image `telegram-dissertation-collector:media-v3` with restart policy `unless-stopped`. Its code is in `/home/ubuntu/telegram-dissertation-collector/scripts/telegram_chat.py`; it polls chats, collects messages and attachments, and can export transcripts. Host data at `/home/ubuntu/telegram-dissertation-collector/data/` is mounted into the container at `/data`.
- `uptime-kuma` (`louislam/uptime-kuma:2.5.11`) is the monitoring service, currently healthy with restart policy `always`; its data persists in the Docker volume `uptime-kuma`. Docker currently publishes its TCP port `3001` on all host interfaces; verify OCI network rules and restrict access if the dashboard is intended to be private.
- Two stopped collector containers remain on the VM: `telegram-dissertation-collector-media-v2-backup` and `telegram-dissertation-collector-previous`. Do not remove them or their shared data volume without confirming they are no longer needed.

## Change guidance

- Keep changes aligned with the existing no-build static-site approach unless a task explicitly calls for a tooling change.
- Preserve the Telegram Mini App and standalone-browser flows. Shared integration behavior belongs in `app/main.js`; page-specific logic belongs with its page.
- Keep calculator units and formulas consistent with the labels and explanatory text in the corresponding HTML page.
- When changing Worker routes or database payloads, update the matching browser calls and relevant setup/privacy documentation.
- Do not put bot tokens, database credentials, API tokens, private keys, or `.env` contents in source, documentation, examples, logs, or commits. Use Worker secrets or local ignored configuration. Never copy credentials from the legacy notes or local `py/credentials.py` / `.env*` files.
- Credentials have appeared in repository notes before. If you encounter exposed or committed credentials, do not repeat them; notify the maintainer and recommend immediate revocation/rotation.
- `app/config.js` contains a public service endpoint, not a place for secrets.
- The relay Docker build must copy only `relay_to_admin.py` and `requirements.txt`; `.dockerignore` must exclude `.env` and credentials.
- Relay failure logs may include update/message IDs, message type, the protected-content flag, and sanitized Telegram errors, but must never include message text, attachments, or credentials. Keep HTTPX request logging above INFO so Bot API URLs cannot expose bot tokens.

## Build, test, and deployment

- There is no project-wide build command. Focused relay tests run with `python -m unittest discover -s py -p test_relay_to_admin.py`.
- For frontend changes, verify the affected page and its behavior in a browser, including Telegram-specific behavior when applicable.
- For Worker changes, use the Wrangler workflow in `README.md`; do not deploy without explicit authorization.
- Python utilities have their own dependency list at `py/requirements.txt`; they are local operational scripts, not part of the static-site build.
- Before finishing, inspect the diff and confirm no credentials, local environment files, generated output, or unrelated files were added.
