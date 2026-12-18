# Platform Terraform i edge produkcyjny

Terraform oraz Ansible przygotowuja hosty i klaster K3s. Aplikacje i ich wewnetrzne Service wdraza Argo CD z repozytorium `facebook-clone-gitops-main`. Docker Compose z repozytorium aplikacji sluzy lokalnemu developmentowi; produkcja nie korzysta z Compose.

## Srodowiska

| Srodowisko | Frontend / GraphQL | REST / OIDC | Upload / CDN |
| --- | --- | --- | --- |
| Dev (Compose + Nuxt na hoście) | `localhost:3000/graphql` -> BFF -> `127.0.0.1:4000/graphql` | `localhost:8080` -> Nginx -> Kong | `localhost:8080/files/` -> tusd; `localhost:8100` -> imgproxy cache |
| Prod (K3s) | `lab-bm.com` -> Nginx -> Nuxt; BFF -> wewnetrzny Apollo Router | `api.lab-bm.com` i `auth.lab-bm.com` -> Nginx -> Kong | `upload.lab-bm.com` -> auth subrequest Nuxt -> tusd; `cdn.lab-bm.com` -> nginx-cdn -> imgproxy -> MinIO |

Kong i Apollo sa rownolegle za Nginxem: Kong obsluguje tylko REST/OIDC, Apollo tylko GraphQL. Przegladarka web wysyla GraphQL same-origin do Nuxt BFF. Nie wysyla ciasteczka do Apollo.

## Cloudflare Tunnel

Tunel cloudflared jest tworzony w namespace `infra` przez role Ansible `argocd_gitops`. Token trafia do Kubernetes Secret `cloudflare-tunnel` (nie do argumentow procesu ani repozytorium). W Cloudflare Zero Trust skonfiguruj publiczne hostnames jako wewnetrzne Service URL:

| Hostname | Service URL |
| --- | --- |
| `lab-bm.com`, `graphql.lab-bm.com`, `api.lab-bm.com`, `auth.lab-bm.com`, `upload.lab-bm.com` | `http://api-gateway.apps.svc.cluster.local:8080` |
| `cdn.lab-bm.com` | `http://nginx-cdn.apps.svc.cluster.local:8098` |

API gateway wybiera backend po `Host` i trasie. Nie tworz publicznego Ingress ani NodePort dla tych serwisow. Gateway ma przyjmowac ruch z cloudflared i zaufanych klientow wewnetrznych, a nie z Internetu.

## Stan wdrozenia w GitOps

Aktualny chart w `charts/backend/templates/edge/api-gateway.yaml` realizuje model brzegowy:
- `/files/` (zarowno `lab-bm.com`, jak i `upload.lab-bm.com`) jest chronione przez `auth_request /_internal/tus-auth` (`nuxt_bff/api/upload/authorize`).
- Nginx rozwiazuje prawdziwe IP klienta z `CF-Connecting-IP` i nadpisuje `X-Forwarded-For` wartoscia `$remote_addr`.
- `k8s/media-cdn.yaml` nie wystawia publicznego Ingressa i ogranicza dostep do CDN przez `NetworkPolicy` do podow `cloudflared`.

## Uruchomienie Terraform

1. Utwórz `terraform.tfvars` z wymaganymi zmiennymi (m.in. `proxmox_endpoint`, `proxmox_api_token`, `container_root_password`, `cloudflare_tunnel_token`, `github_repo_username`, `github_repo_password`).
   - Do Proxmoxa użyj dedykowanego tokenu API (`user@realm!tokenid=secret`) zamiast hasła `root@pam`.
2. Uruchom provisioning na stanie lokalnym:

```bash
terraform init
terraform plan
terraform apply
```

### Zdalny stan w Cloudflare R2 (opcjonalnie / zalecane)

Po utworzeniu prywatnego bucketa `terraform-state` i tokenu R2 w Cloudflare Dashboard:

```bash
cp backend.tf.example backend.tf
# ustaw Account ID w backend.tf, a następnie:
export AWS_ACCESS_KEY_ID="<R2_ACCESS_KEY_ID>"
export AWS_SECRET_ACCESS_KEY="<R2_SECRET_ACCESS_KEY>"
terraform init -migrate-state
```

Nie commituj `terraform.tfvars`, `backend.tf`, lokalnego stanu (`*.tfstate`) ani kluczy API. Sekrety przekazuj przez zmienne środowiskowe (`TF_VAR_*`), Ansible Vault lub HashiCorp Vault.