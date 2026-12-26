#!/usr/bin/env sh
set -eu

: "${PRODUCTION_API_URL:?Set PRODUCTION_API_URL to the HTTPS API root}"

case "$PRODUCTION_API_URL" in
  https://*) ;;
  *) echo "PRODUCTION_API_URL must use HTTPS." >&2; exit 2 ;;
esac

health="$(curl -fsS --max-time 30 "${PRODUCTION_API_URL%/}/health")"
printf '%s\n' "$health"

echo "$health" | grep -q '"status":"ok"' || exit 1
