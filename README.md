# Infrastructure & GitOps Platform

Declarative infrastructure provisioning, Kubernetes cluster hardening, and Argo CD GitOps delivery for the distributed social & E2EE messaging platform.

## Architecture Overview

```text
facebook-clone-gitops/
├── terraform/              # Proxmox LXC/VM & Wazuh SIEM provisioning
├── ansible/                # OS hardening, K3s, Cilium CNI, Falco, GPU & OOM-Shield setup
│   └── roles/
│       ├── k3s_server/     # K3s control plane, audit policy & resource guardrails
│       ├── cilium/         # Cilium eBPF CNI, Hubble UI & Zero-Trust network policies
│       ├── falco/          # Runtime kernel security & custom Falco rules
│       ├── argocd_gitops/  # Argo CD bootstrap & GitOps controller
│       ├── nvidia_container/ # GPU container runtime for AI/ML workloads
│       ├── proxmox_gpu/    # Proxmox GPU passthrough configuration
│       └── oom_shield/     # Systemd deployment for eBPF OOM-Shield daemon
├── azure/                  # Azure Bicep templates (e.g. e2ee-key-auditor)
├── k8s/                    # Cluster-level K8s manifests (media CDN, Pyroscope eBPF, LinkGuard BPF LSM DaemonSet)
├── argocd/                 # Argo CD Application & AppProject definitions
├── charts/                 # Helm charts for platform services & edge gateways
├── scripts/                # Cluster automation & validation helpers
└── .github/workflows/      # CI/CD for Terraform, Ansible & GitOps manifest validation
```

## Key Engineering Highlights

- **GitOps Delivery (Argo CD):** Declarative cluster state in `argocd/` and `charts/` with automated sync and drift detection.
- **Zero-Trust & Runtime Security:** Cilium eBPF network policies, cert-manager gRPC mTLS PKI (`charts/backend/templates/security/grpc-mtls-pki.yaml`), Falco runtime threat detection, and K3s audit policies.
- **Infrastructure as Code (Terraform + Ansible):** End-to-end automated provisioning via `deploy.sh` and `.github/workflows/infra-pipeline.yml` (Proxmox -> K3s -> Cilium -> Argo CD -> GPU/Wazuh).
- **Observability & Continuous Profiling:** Pyroscope + Grafana Alloy eBPF DaemonSet (`charts/observability/templates/pyroscope.yaml`), OpenTelemetry, Prometheus, Grafana, Loki, and Tempo integration.

## Related Repositories

- **Application Monorepo:** `Facebook-clone` (microservices, GraphQL Federation, E2EE, AI recommendations, web & mobile, local `compose/`).
- **eBPF OOM-Shield:** `oom-shield` (standalone Rust + eBPF kernel-level OOM protection & TCP zero-window backpressure engine).
