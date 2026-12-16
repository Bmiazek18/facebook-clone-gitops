# GitOps

Argo CD czyta ten katalog jako jedną aplikację nadrzędną i wdraża charty z `charts/`.

| Hostname (Cloudflare Tunnel) | Docelowy Service w klastrze | Odpowiedzialność Edge |
| --- | --- | --- |
| `lab-bm.com` | `http://api-gateway.apps.svc.cluster.local:8080` | Nginx -> `facebook-frontend-svc:3000`; `/graphql` pozostaje Nuxt BFF; `/files/` chronione przez `auth_request` |
| `graphql.lab-bm.com` | `http://api-gateway.apps.svc.cluster.local:8080` | Nginx auth gate (`X-BFF-Secret` lub `Bearer JWT`) -> `apollo-router.apps.svc.cluster.local:4000` |
| `api.lab-bm.com`, `auth.lab-bm.com` | `http://api-gateway.apps.svc.cluster.local:8080` | Nginx -> `kong-gateway.apps.svc.cluster.local:8000` -> REST / Keycloak |
| `upload.lab-bm.com` | `http://api-gateway.apps.svc.cluster.local:8080` | Nginx `auth_request` -> Nuxt, strumień body -> `tusd.apps.svc.cluster.local:1080` |
| `cdn.lab-bm.com` | `http://nginx-cdn.apps.svc.cluster.local:8098` | cache Nginx -> `imgproxy:8080` -> MinIO |

Kong (`kong-gateway`) i Apollo Router (`apollo-router`) działają równolegle za Nginxem (`api-gateway`). Kong obsługuje wyłącznie REST/OIDC i nie znajduje się na ścieżce GraphQL.
