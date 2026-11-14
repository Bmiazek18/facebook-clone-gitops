# Standalone Static Swagger UI Enterprise Deployment

This directory contains the production-grade, isolated static Swagger UI container and GitOps specifications for the Facebook Clone API documentation.

## Architecture & Enterprise Separation

In enterprise zero-trust architectures, documentation must not burden the Backend-For-Frontend (BFF) runtime or introduce external supply-chain attack vectors.

```
                    Internet / Corporate Network
                                 │
                                 ▼
                 ┌───────────────────────────────┐
                 │  Kubernetes Ingress (Traefik)  │
                 │   + Keycloak SSO ForwardAuth  │
                 └───────────────┬───────────────┘
                                 │ Authenticated Session Only
                                 ▼
                   ┌───────────────────────────┐
                   │  swagger-ui Service:80    │
                   └─────────────┬─────────────┘
                                 │
                                 ▼
      ┌────────────────────────────────────────────────────────┐
      │ Pod: swagger-ui (nginx-unprivileged UID 101)           │
      │                                                        │
      │ • Local Swagger UI v5.29.0 Assets (Zero CDN calls)     │
      │ • Strict CSP: script-src 'self' (No unsafe-inline)    │
      │ • Try It Out: DISABLED in production                   │
      │ • Multi-Environment Specs: Prod, Staging, Dev          │
      └────────────────────────────────────────────────────────┘
```

## Security Controls

1. **Immutable Artifact & Digest Pinning**:
   - Docker base image pinned by digest: `nginxinc/nginx-unprivileged:1.27.4-alpine@sha256:d826a454f762aebe6c3741ec85c8e312b988f0abec28f2de4457e0fa0c1bf5c8`.
   - Swagger UI pinned to exact version `5.29.0` (no floating `@5` or `latest` tags).
   - Kubernetes Deployment references immutable image digests.

2. **100% Local Assets (Zero External CDN)**:
   - All JS, CSS, and favicon assets are bundled within the container image.
   - Zero outbound requests to Google Fonts, unpkg, cdnjs, or unapproved domains.

3. **Strict Content Security Policy (CSP)**:
   - Zero `unsafe-inline` scripts.
   - Zero `unsafe-eval`.
   - `Content-Security-Policy: default-src 'self'; script-src 'self'; style-src 'self'; img-src 'self' data:; connect-src 'self'; font-src 'self'; object-src 'none'; base-uri 'self'; frame-ancestors 'none';`

4. **Keycloak SSO / Ingress ForwardAuth**:
   - Access to `https://docs.lab-bm.com` is protected via OAuth2-Proxy / Keycloak SSO at the Ingress layer.
   - Unauthenticated callers cannot read the documentation UI or OpenAPI specifications.

5. **Sanitized Environment Specifications**:
   - Separate specs for Production (`openapi.prod.yaml`), Staging (`openapi.staging.yaml`), and Dev (`openapi.dev.yaml`).
   - Zero production secrets, API keys, or live bearer tokens in schema examples.

6. **"Try it out" Execution Disabled**:
   - `supportedSubmitMethods: []` is enforced in `swagger-initializer.js`.
   - Prevents unauthorized, untracked, or accidental mutating calls from documentation browsers against live production services.

7. **BFF Hardening**:
   - The BFF (`web`) no longer exposes `/swagger` or bundles `swagger-ui-dist`.
   - `/openapi.yaml` on the BFF requires authentication in production.
