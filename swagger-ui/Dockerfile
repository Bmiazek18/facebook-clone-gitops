# Pin unprivileged Nginx base image by exact digest for immutable reproducible builds
FROM nginxinc/nginx-unprivileged:1.27.4-alpine@sha256:d826a454f762aebe6c3741ec85c8e312b988f0abec28f2de4457e0fa0c1bf5c8

LABEL maintainer="Facebook Clone Engineering <engineering@lab-bm.com>"
LABEL description="Hardened static Swagger UI standalone distribution with pinned OpenAPI specs"
LABEL org.opencontainers.image.source="https://github.com/Bmiazek18/Facebook-clone1"
LABEL org.opencontainers.image.version="5.29.0"

USER root

# Clean default assets
RUN rm -rf /usr/share/nginx/html/*

# Copy local, pinned Swagger UI static bundle (Zero CDN dependencies)
COPY static/ /usr/share/nginx/html/

# Copy multi-environment immutable OpenAPI specifications
COPY specs/ /usr/share/nginx/html/specs/

# Copy hardened nginx configuration with strict CSP
COPY nginx.conf /etc/nginx/conf.d/default.conf

# Set permissions for unprivileged execution (user nginx UID 101)
RUN chown -R 101:101 /usr/share/nginx/html && \
    chmod -R 555 /usr/share/nginx/html && \
    chmod -R 444 /usr/share/nginx/html/specs/*.yaml

USER 101

EXPOSE 8080

HEALTHCHECK --interval=10s --timeout=3s --retries=3 --start-period=5s \
  CMD wget --no-verbose --tries=1 --spider http://localhost:8080/healthz || exit 1

CMD ["nginx", "-g", "daemon off;"]
