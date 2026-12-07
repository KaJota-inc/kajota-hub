#!/usr/bin/env bash
# coach-hedera — Coach x402 on Hedera (Node, plain http server on :8120).
# Vendored under /srv/extra (NOT apps/) so adding it never invalidates the
# `COPY apps` layer and the sibling venvs. Config is namespaced CHED_; nothing
# is required in the Render dashboard: the payee/team ids are public, and the
# quote-nonce secret is generated once onto the persistent disk.
set -euo pipefail
# Never inherit another app's generic vars (e.g. a shared GEMINI key).
unset GEMINI_API_KEY GEMINI_MODEL NONCE_SECRET USED_TXIDS_FILE PRICE_TINYBARS HEDERA_MIRROR || true

export PORT=8120
export HEDERA_PAYEE_ACCOUNT="${CHED_HEDERA_PAYEE_ACCOUNT:-0.0.11768485}"
export TEAM_ACCOUNTS="${CHED_TEAM_ACCOUNTS:-0.0.11768477}"

DATA="${CHED_DATA_DIR:-/srv/data/coach-hedera}"
mkdir -p "$DATA" && chmod 700 "$DATA"
export USED_TXIDS_FILE="$DATA/used-txids.json"
if [[ -n "${CHED_NONCE_SECRET:-}" ]]; then
  export NONCE_SECRET="$CHED_NONCE_SECRET"
else
  [[ -s "$DATA/nonce-secret" ]] || ( umask 077; head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n' > "$DATA/nonce-secret" )
  NONCE_SECRET="$(cat "$DATA/nonce-secret")"; export NONCE_SECRET
fi
# Optional: a dedicated, spend-capped key set as CHED_GEMINI_API_KEY; template answers otherwise.
if [[ -n "${CHED_GEMINI_API_KEY:-}" ]]; then export GEMINI_API_KEY="$CHED_GEMINI_API_KEY"; fi

cd "${CHED_APP_DIR:-/srv/extra/coach-hedera}"
exec node server.mjs
