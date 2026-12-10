#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

for command_name in vault kubectl base64 jq; do
  if ! command -v "$command_name" >/dev/null 2>&1; then
    printf 'Missing required command: %s\n' "$command_name" >&2
    exit 1
  fi
done

tmp_dir="$(mktemp -d)"
cleanup() {
  unset VAULT_TOKEN client_secret
  rm -f "$tmp_dir"/*
  rmdir "$tmp_dir" 2>/dev/null || true
}
trap cleanup EXIT

printf 'Vault tenant ID: '
read -r tenant_id
printf 'Vault Entra application client ID: '
read -r client_id
printf 'Your exact Entra preferred_username: '
read -r user_principal_name
printf 'Initial Vault root token (hidden input): '
read -r -s VAULT_TOKEN
printf '\n'
printf 'Entra application client secret (hidden input): '
read -r -s client_secret
printf '\n'

if [[ ! "$tenant_id" =~ ^[0-9a-fA-F-]{36}$ || ! "$client_id" =~ ^[0-9a-fA-F-]{36}$ ]]; then
  printf 'Tenant ID and client ID must be GUIDs.\n' >&2
  exit 1
fi
if [[ -z "$user_principal_name" || -z "$VAULT_TOKEN" || -z "$client_secret" ]]; then
  printf 'The user name, Vault root token, and Entra client secret are required.\n' >&2
  exit 1
fi

export VAULT_TOKEN
export VAULT_ADDR="${VAULT_ADDR:-https://localhost:8200}"
ca_file="$PWD/vault-ca.crt"
kubectl get secret vault-ca -n apps -o 'jsonpath={.data.tls\.crt}' |
  base64 --decode >"$ca_file"
export VAULT_CACERT="$ca_file"
printf '%s' "$client_secret" >"$tmp_dir/entra-client-secret"
unset client_secret

vault status >/dev/null

if ! vault auth list -format=json | jq -e 'has("oidc/")' >/dev/null; then
  vault auth enable oidc
fi

cat >"$tmp_dir/app-secrets.hcl" <<'POLICY'
path "secret/metadata" {
  capabilities = ["list"]
}
path "secret/metadata/*" {
  capabilities = ["list"]
}
path "secret/data/backend-runtime-secrets" {
  capabilities = ["read", "create", "update"]
}
path "secret/metadata/backend-runtime-secrets" {
  capabilities = ["read", "list"]
}
path "secret/data/keycloak-runtime-secrets" {
  capabilities = ["read", "create", "update"]
}
path "secret/metadata/keycloak-runtime-secrets" {
  capabilities = ["read", "list"]
}
path "secret/data/grafana-runtime-secrets" {
  capabilities = ["read", "create", "update"]
}
path "secret/metadata/grafana-runtime-secrets" {
  capabilities = ["read", "list"]
}
POLICY

vault policy write app-secrets "$tmp_dir/app-secrets.hcl"

vault write auth/oidc/config \
  "oidc_discovery_url=https://login.microsoftonline.com/${tenant_id}/v2.0" \
  "oidc_client_id=${client_id}" \
  "oidc_client_secret=@${tmp_dir}/entra-client-secret" \
  default_role=entra-user

claims_json="$(jq -cn --arg upn "${user_principal_name}" '{preferred_username: $upn}')"
vault write auth/oidc/role/entra-user \
  role_type=oidc \
  user_claim=preferred_username \
  oidc_scopes=profile,email \
  allowed_redirect_uris=http://localhost:8250/oidc/callback \
  allowed_redirect_uris=https://localhost:8200/ui/vault/auth/oidc/oidc/callback \
  "bound_audiences=${client_id}" \
  "bound_claims=${claims_json}" \
  token_policies=app-secrets \
  ttl=1h

printf '\nVault Entra OIDC is configured for %s.\n' "${user_principal_name}"
printf 'Sign in at https://localhost:8200/ui using OIDC and role entra-user.\n'
