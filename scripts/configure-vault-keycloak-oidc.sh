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

DEFAULT_ISSUER="https://auth.lab-bm.com/realms/facebook-clone"
printf 'Keycloak OIDC issuer URL [%s]: ' "$DEFAULT_ISSUER"
read -r issuer_url
issuer_url="${issuer_url:-$DEFAULT_ISSUER}"
issuer_url="${issuer_url%/}"

printf 'Keycloak Vault OIDC client ID [vault-oidc]: '
read -r client_id
client_id="${client_id:-vault-oidc}"

printf 'Your exact Keycloak preferred_username: '
read -r username

printf 'Initial Vault root token (hidden input): '
read -r -s VAULT_TOKEN
printf '\n'
printf 'Keycloak client secret (hidden input): '
read -r -s client_secret
printf '\n'

if [[ -z "$username" || -z "$VAULT_TOKEN" || -z "$client_secret" ]]; then
  printf 'The username, Vault root token, and Keycloak client secret are required.\n' >&2
  exit 1
fi

export VAULT_TOKEN
export VAULT_ADDR="${VAULT_ADDR:-https://localhost:8200}"
ca_file="$tmp_dir/vault-ca.crt"
kubectl get secret vault-ca -n apps -o 'jsonpath={.data.tls\.crt}' |
  base64 --decode >"$ca_file"
export VAULT_CACERT="$ca_file"
printf '%s' "$client_secret" >"$tmp_dir/keycloak-client-secret"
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
  "oidc_discovery_url=${issuer_url}" \
  "oidc_client_id=${client_id}" \
  "oidc_client_secret=@${tmp_dir}/keycloak-client-secret" \
  default_role=platform-admin

claims_json="$(jq -cn --arg user "${username}" '{preferred_username: $user}')"
vault write auth/oidc/role/platform-admin \
  role_type=oidc \
  user_claim=preferred_username \
  oidc_scopes=profile,email \
  allowed_redirect_uris=http://localhost:8250/oidc/callback \
  allowed_redirect_uris=https://localhost:8200/ui/vault/auth/oidc/oidc/callback \
  "bound_audiences=${client_id}" \
  "bound_claims=${claims_json}" \
  token_policies=app-secrets \
  ttl=1h

printf '\nVault Keycloak OIDC is configured for %s (%s).\n' "${username}" "${issuer_url}"
printf 'Sign in at https://localhost:8200/ui using OIDC and role platform-admin.\n'
