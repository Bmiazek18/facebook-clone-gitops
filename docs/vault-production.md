# Vault production setup

This repository now runs Vault with TLS and persistent Raft storage. It is still a **single-node Vault** on the current single-node K3s/local-path setup. That protects data across a pod restart, but it does not provide high availability, node-loss recovery, automatic unsealing, or off-site backups. Do not treat this as a production service until those are added and recovery is tested.

## Before syncing Argo CD

The old Vault ran in dev mode: its data was only in memory. The old token and several application passwords were committed to Git. Assume those values are exposed.

The Ansible config in the app repo pins K3s to `v1.28.9+k3s1`. ESO is pinned here to `0.10.5` as a compatibility bridge; that ESO release is no longer maintained. This is not a supported production platform. Upgrade K3s in a planned maintenance window, then move ESO to a supported release tested against that Kubernetes version before calling the deployment production-ready. I have not changed the live-cluster version automatically.

K3s Secret encryption is also not enabled in the checked-in Ansible config. ESO creates ordinary Kubernetes Secrets, so Vault does not by itself protect their copies stored in the cluster database. Enable and verify K3s Secret encryption as part of the planned cluster upgrade, then re-encrypt existing Secrets. Follow the K3s migration procedure; simply adding the flag does not safely migrate an existing cluster.

1. If the old Vault is still running and contains passwords currently used by databases, export the required values to a secure, encrypted offline location before syncing. Do not commit the export or paste it into chat. Do not assume the old Vault PVC contains a backup; dev mode did not persist its data there.
2. Plan a maintenance window. The Keycloak and Grafana pods will not start until their Vault secrets exist. Backend database provisioning now fails closed if required application passwords are missing; it no longer falls back to `postgres`.
3. Back up the application databases and test their restore before changing credentials.

## Initialize Vault once

After Argo has created the Vault pod and its TLS certificate:

```powershell
kubectl exec -it -n apps vault-0 -- vault operator init -key-shares=5 -key-threshold=3
```

Store the five unseal keys and initial root token offline, separately from the cluster. Never put them in Git, a Kubernetes manifest, or a normal Kubernetes Secret. The root token is only for setup and recovery; revoke it after setup if it is no longer needed.

Unseal with any three different keys:

```powershell
kubectl exec -it -n apps vault-0 -- vault operator unseal
```

Run the command three times, entering a different key each time. Log in interactively, then configure the KV store and Kubernetes auth from a shell inside the Vault pod:

```powershell
kubectl exec -it -n apps vault-0 -- sh
```

```sh
export VAULT_ADDR=https://127.0.0.1:8200
export VAULT_CACERT=/vault/tls/ca.crt
printf 'Vault root token: '
read -r -s VAULT_TOKEN
printf '\n'
export VAULT_TOKEN
vault token lookup
vault secrets enable -path=secret kv-v2
vault auth enable kubernetes
vault write auth/kubernetes/config \
  kubernetes_host=https://kubernetes.default.svc \
  token_reviewer_jwt="$(cat /var/run/secrets/kubernetes.io/serviceaccount/token)" \
  kubernetes_ca_cert=@/var/run/secrets/kubernetes.io/serviceaccount/ca.crt
```

Create a policy that can only read the three application paths ESO needs:

```sh
cat >/tmp/eso-read.hcl <<'EOF'
path "secret/data/backend-runtime-secrets" { capabilities = ["read"] }
path "secret/data/keycloak-runtime-secrets" { capabilities = ["read"] }
path "secret/data/grafana-runtime-secrets" { capabilities = ["read"] }
EOF
vault policy write eso-read /tmp/eso-read.hcl
vault write auth/kubernetes/role/external-secrets \
  bound_service_account_names=external-secrets \
  bound_service_account_namespaces=external-secrets \
  audience=vault policies=eso-read ttl=1h
```

ESO uses this short-lived, read-only identity. App pods do not receive Vault's root token.

## Set up human login with Microsoft Entra ID

The root token is only used for initial setup. For daily access, use the OIDC role configured by scripts/configure-vault-entra-oidc.ps1. It grants one Entra user access to the three application secret records, without permission to change Vault auth or policies.

1. In Microsoft Entra, create a single-tenant app registration for Vault.
2. Add these redirect URIs to the registration:
   - Web: https://localhost:8200/ui/vault/auth/oidc/oidc/callback
   - Mobile and desktop: http://localhost:8250/oidc/callback
3. Create a client secret for the app. Copy its value; the setup script prompts for it without echoing it and writes it briefly to a temporary file before sending it to Vault.
4. After the Vault certificate has renewed with the localhost name, start a port-forward in one PowerShell window:

   ~~~powershell
   kubectl port-forward -n apps svc/vault-api 8200:8200
   ~~~

5. In another PowerShell window, download the public Vault CA certificate and configure OIDC. Substitute the tenant ID, app client ID, and the exact Entra preferred_username for your account:

   ~~~powershell
   $encodedCa = kubectl get secret vault-ca -n apps -o jsonpath="{.data.tls\.crt}"
   [IO.File]::WriteAllBytes("$PWD\vault-ca.crt", [Convert]::FromBase64String($encodedCa))
   Import-Certificate -FilePath "$PWD\vault-ca.crt" -CertStoreLocation Cert:\CurrentUser\Root
   $oidcParams = @{
     TenantId = "<tenant-guid>"
     ClientId = "<application-guid>"
     UserPrincipalName = "<your-Entra-sign-in-name>"
     CaCertificate = "$PWD\vault-ca.crt"
   }
   .\scripts\configure-vault-entra-oidc.ps1 @oidcParams
   ~~~

If you prefer Bash (Linux, WSL, or Git Bash), keep the port-forward running and run this from the GitOps repository root:

   ~~~bash
   bash scripts/configure-vault-entra-oidc.sh
   ~~~

The Bash script asks for the tenant ID, app client ID, Entra sign-in name, root token, and client secret. It retrieves the public CA certificate into the ignored local file vault-ca.crt and uses a temporary file only while sending the client secret to Vault. On Windows, trust the CA for browser sign-in with PowerShell:

   ~~~powershell
   Import-Certificate -FilePath "$PWD\vault-ca.crt" -CertStoreLocation Cert:\CurrentUser\Root
   ~~~

The script asks for the initial root token and Entra client secret as hidden input. It creates a read/write policy for the application's runtime secret records and binds it to the specified Entra user. Do not put the client secret, root token, or API keys in GitHub Actions variables or commit them.

To sign in later, start the same port-forward, open https://localhost:8200/ui, select OIDC, and enter role entra-user. ESO continues to use Kubernetes authentication; this human login does not change application access.

## Add the runtime values

Write values to Vault from the same authenticated shell. Use strong, unique values. For an existing installation, coordinate each password change with its database/service and update both sides in a maintenance window; changing a Vault value alone does not change a password already stored inside a database.

`secret/backend-runtime-secrets` must contain these keys:

```text
SPRING_DATASOURCE_USERNAME
SPRING_DATASOURCE_PASSWORD
POSTGRES_USER_APP_PASSWORD
POSTGRES_FEED_APP_PASSWORD
POSTGRES_NOTIFICATION_APP_PASSWORD
CLICKHOUSE_ADMIN_USER
CLICKHOUSE_ADMIN_PASSWORD
CLICKHOUSE_USER
CLICKHOUSE_PASSWORD
REDIS_USER_APP_PASSWORD
REDIS_FEED_APP_PASSWORD
MINIO_ROOT_USER
MINIO_ROOT_PASSWORD
MINIO_ACCESS_KEY
MINIO_SECRET_KEY
NEO4J_USER
NEO4J_PASSWORD
MQTT_USERNAME
MQTT_PASSWORD
LINK_SHIM_SECRET
MEILI_MASTER_KEY
SENTRY_DSN
LANGFUSE_PUBLIC_KEY
LANGFUSE_SECRET_KEY
HUGGING_FACE_HUB_TOKEN
```

Put application API credentials in this Vault path using the exact key names above. For example, add the Hugging Face token as `HUGGING_FACE_HUB_TOKEN`, Sentry as `SENTRY_DSN`, and Langfuse credentials as `LANGFUSE_PUBLIC_KEY` and `LANGFUSE_SECRET_KEY`. ESO syncs them to `backend-runtime-secrets`; the deployment templates expose only the keys each workload requests. Do not put these values in `values.yaml`, Docker build arguments, image layers, or GitHub workflow files.

MinIO now also reads `MINIO_ROOT_USER` and `MINIO_ROOT_PASSWORD` from this Vault path. The MinIO Tenant needs a generated `config.env` entry with these values. For an existing MinIO installation, seed the current working credentials first, or rotate them with MinIO available and data backed up; changing only the Kubernetes Secret can interrupt access to existing data.

The Keycloak realm export no longer seeds the `testuser` account that had a fixed password. If this realm was already imported into a running Keycloak, disable or delete that existing test account in the Admin Console and rotate its password: startup import skips a realm that already exists.

The production pipeline should build and push an immutable image, then update the GitOps image tag; Argo CD deploys it and ESO fetches runtime keys. Keep credentials needed only by GitHub Actions in a protected GitHub Environment Secret, or use OIDC/federated identity where supported. Do not put Vault's root token or a long-lived cluster kubeconfig in pipeline variables.

Also create `secret/keycloak-runtime-secrets` with `KEYCLOAK_DB_PASSWORD`, `KEYCLOAK_ADMIN_PASSWORD`, and `FACEBOOK_LOGIN_SECRET`; and `secret/grafana-runtime-secrets` with `GRAFANA_ADMIN_PASSWORD`. These names map directly to the ExternalSecrets in the charts.

Once the values are written, check that `vault-backend` is Ready and that the three generated Kubernetes Secrets contain the expected keys. Restart workloads after changing credentials stored in environment variables; Kubernetes does not update a running process's environment when a Secret changes.

## Recovery and ongoing operations

- A Vault pod restart on the same node should keep its Raft data on the PVC, but Vault will be sealed. Unseal it with three offline keys. Without an external seal service, a machine restart can require manual work before apps regain secrets.
- Back up Vault Raft snapshots regularly to encrypted storage outside this cluster, and rehearse restoring one. A PVC on the same node is not a backup.
- For real production availability, first move to a supported, multi-node Kubernetes cluster and deploy at least three Vault Raft voters on independent persistent disks. Configure an external auto-unseal key service and monitor seal state, storage, certificates, and snapshot age.
- Rotate the previously committed passwords and any tokens that were deployed. The configuration change cannot revoke values already copied from Git or from the old cluster.
