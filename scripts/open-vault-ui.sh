#!/usr/bin/env bash
set -euo pipefail

NAMESPACE="${VAULT_NAMESPACE:-apps}"
LOCAL_PORT="${VAULT_LOCAL_PORT:-8200}"
VAULT_UI_URL="https://localhost:${LOCAL_PORT}/ui"

if ! command -v kubectl >/dev/null 2>&1; then
  echo "Error: kubectl is not installed." >&2
  exit 1
fi

PF_PID=""
cleanup() {
  if [[ -n "$PF_PID" ]] && kill -0 "$PF_PID" 2>/dev/null; then
    kill "$PF_PID" 2>/dev/null || true
  fi
}
trap cleanup EXIT INT TERM

echo "Starting port-forward to svc/vault-api in namespace ${NAMESPACE} on port ${LOCAL_PORT}..."
kubectl port-forward -n "${NAMESPACE}" svc/vault-api "${LOCAL_PORT}:8200" >/dev/null 2>&1 &
PF_PID=$!

for _ in $(seq 1 30); do
  if ! kill -0 "$PF_PID" 2>/dev/null; then
    echo "Error: kubectl port-forward exited unexpectedly." >&2
    exit 1
  fi
  if nc -z 127.0.0.1 "${LOCAL_PORT}" 2>/dev/null; then
    break
  fi
  sleep 0.5
done

echo "Vault UI ready at ${VAULT_UI_URL} (OIDC role: platform-admin). Press Ctrl+C to stop."
if command -v open >/dev/null 2>&1; then
  open "${VAULT_UI_URL}"
elif command -v xdg-open >/dev/null 2>&1; then
  xdg-open "${VAULT_UI_URL}"
fi

wait "$PF_PID"
