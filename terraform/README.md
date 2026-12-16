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

## Stan GitOps do sprawdzenia przed aktywacja hostow

Aktualnie dostepny checkout `C:\Users\barte\Desktop\facebook-clone-gitops-main` nie realizuje jeszcze powyzszego modelu: chart backendu nie wdraza Konga, jego Nginx wysyla `/graphql` bezposrednio do Apollo i `/files/` bez auth subrequest, a opis Argo CD mapuje `api.lab-bm.com` na Apollo. Chart Apollo uzywa tez standardowego obrazu Routera zamiast custom pluginu JWT/revocation z repozytorium aplikacji. Osobny manifest CDN zawieral publiczny Kubernetes Ingress; zostal usuniety z `infra/k8s/media-cdn.yaml`, a dostep do CDN ogranicza NetworkPolicy do podow cloudflared.

Publiczne hostname'y mozna aktywowac dopiero po uzgodnieniu i wdrozeniu tych zmian w GitOps. Szczegoly architektury, braki i komendy sprawdzajace sa w [docs/edge-deployment.md](../../docs/edge-deployment.md) oraz [docs/edge-security-rationale.md](../../docs/edge-security-rationale.md).

## Uruchomienie Terraform

```bash
cp terraform.tfvars.example terraform.tfvars
terraform init
terraform plan
terraform apply
```

Nie commituj `terraform.tfvars`, lokalnego stanu ani tokenu Tunnel. Sekrety przekazuj przez Ansible Vault lub zewnetrzny secret manager.