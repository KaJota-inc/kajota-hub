#!/usr/bin/env bash
# coach-hedera — Coach x402 on Hedera, v2 (Node, plain http server on :8120).
# Vendored under /srv/extra (NOT apps/) so adding it never invalidates the
# `COPY apps` layer and the sibling venvs.
#
# Config is namespaced CHED_. Coach reads only the names in COACH_VARS; each is
# first cleared, so nothing leaks in from another app (a shared GEMINI key, a
# PAUSED flag, a SPEND_* cap), then taken from CHED_<NAME> if that is set.
# Public ids default below. The only secret is CHED_COACH_ACCOUNT_KEY; without
# it Coach still sells calls but buys no inputs and writes no ledger.
set -euo pipefail

COACH_VARS=(
  AGENT_ID COACH_ACCOUNT_KEY GEMINI_API_KEY GEMINI_MODEL GEMINI_TIMEOUT_MS
  HEDERA_MIRROR HEDERA_PAYEE_ACCOUNT INPUT_MODEL INPUT_SELLERS INPUT_URL
  LEDGER_OVERHEAD_TINYBAR LEDGER_TOPIC_ID MAX_PAYMENT_AGE_S NONCE_SECRET
  NONCE_TTL_S PAUSED PORT PRICE_MARGIN_BPS PRICE_MAX_TINYBARS PRICE_TINYBARS
  PROOFS_PER_MIN PUBLIC_URL SHUTDOWN_FLOOR_TINYBAR SPEND_DAILY_CAP_TINYBAR
  SPEND_MAX_PER_CALL_TINYBAR SPEND_RESERVE_FLOOR_TINYBAR SPEND_STATE_FILE
  TEAM_ACCOUNTS TRUST_PROXY USED_TXIDS_FILE
)
for name in "${COACH_VARS[@]}"; do
  unset "$name"
  ched="CHED_$name"
  if [[ -n "${!ched:-}" ]]; then export "$name=${!ched}"; fi
done
# Node and HTTP-client knobs that could weaken the mirror-node checks of
# payment proofs (TLS off, a proxy, extra CAs, injected code): never inherited.
unset NODE_OPTIONS NODE_TLS_REJECT_UNAUTHORIZED NODE_EXTRA_CA_CERTS NODE_PATH \
  HTTP_PROXY HTTPS_PROXY ALL_PROXY NO_PROXY http_proxy https_proxy all_proxy no_proxy
# Keep only the mapped copy of the key in Coach's process.
unset CHED_COACH_ACCOUNT_KEY
# Kill switch fails closed: any value other than an explicit off pauses.
if [[ -n "${PAUSED:-}" ]]; then
  case "$(echo "$PAUSED" | tr -d '[:space:]' | tr '[:upper:]' '[:lower:]')" in
    0|false|no|off) unset PAUSED ;;
    *) export PAUSED=1 ;;
  esac
fi

# Public testnet ids. Coach v2's account both receives payments and pays for
# inputs, so CHED_COACH_ACCOUNT_KEY must be THIS account's key.
export HEDERA_PAYEE_ACCOUNT="${HEDERA_PAYEE_ACCOUNT:-0.0.11787610}"
export TEAM_ACCOUNTS="${TEAM_ACCOUNTS:-0.0.11768477,0.0.11768485}"  # test agent + v1 payee: shown, never revenue
export INPUT_SELLERS="${INPUT_SELLERS:-0.0.11716689}"               # the only seller Coach may pay
export LEDGER_TOPIC_ID="${LEDGER_TOPIC_ID:-0.0.11787611}"           # HCS topic for Coach's ledger
export PUBLIC_URL="${PUBLIC_URL:-https://kajota-hub.onrender.com/coach-hedera}"

# Fixed by the hub, never configurable: the port Caddy proxies to, and the
# client-IP rule. Caddy sets X-Forwarded-For to Cloudflare's CF-Connecting-IP,
# so trusting it gives each client its own rate-limit bucket; without it every
# request would share Caddy's 127.0.0.1 bucket.
export PORT=8120
export TRUST_PROXY=1

# State lives on the persistent disk, so a deploy resets neither the replay list
# nor the daily spend cap. ONE instance only: the spend file is locked per
# process and is not safe to share between concurrently running containers.
DATA="${CHED_DATA_DIR:-/srv/data/coach-hedera}"
mkdir -p "$DATA" && chmod 700 "$DATA"
# If the state is not on its own filesystem (the persistent disk is missing or
# unmounted), every deploy would start a fresh daily cap. Then Coach may still
# sell, but it gets no key, so it can never spend.
if [[ "$(stat -c %d "$DATA")" == "$(stat -c %d /)" ]]; then
  echo "coach-hedera: $DATA is not on a persistent disk; refusing to spend (key dropped)" >&2
  unset COACH_ACCOUNT_KEY
fi
export USED_TXIDS_FILE="$DATA/used-txids.json"
export SPEND_STATE_FILE="$DATA/spend.json"
if [[ -z "${NONCE_SECRET:-}" ]]; then
  [[ -s "$DATA/nonce-secret" ]] || ( umask 077; head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n' > "$DATA/nonce-secret" )
  NONCE_SECRET="$(cat "$DATA/nonce-secret")"; export NONCE_SECRET
fi

cd "${CHED_APP_DIR:-/srv/extra/coach-hedera}"
exec node server.mjs
