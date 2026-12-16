# Platform Ansible Automation

Ten katalog odpowiada za idempotentną konfigurację systemów operacyjnych, passthrough GPU NVIDIA, klastra K3s oraz wdrożenie Argo CD i GitOps w oparciu o modułowe **Ansible Roles**.

## Struktura

```
infra/ansible/
├── ansible.cfg            # Konfiguracja Ansible (timeouty, pipelining)
├── group_vars/
│   └── all.yml            # Domyślne zmienne globalne
├── roles/
│   ├── proxmox_gpu/       # Konfiguracja udev i passthrough GPU na hoście Proxmox
│   ├── system_common/     # Pakiety bazowe, sysctl, symlinki dla kontenera LXC
│   ├── security_hardening/# Limity journald, sysctl hardening, fail2ban SSH
│   ├── k3s_server/        # Instalacja K3s, drop-in systemd, audit logging
│   ├── cilium/            # Cilium eBPF CNI, WireGuard encryption, Hubble UI, L7 Zero-Trust
│   ├── nvidia_container/  # NVIDIA Container Toolkit, CDI specs, containerd runtime
│   ├── argocd_gitops/     # Namespaces, Argo CD, Cloudflare Tunnel, root app
│   ├── falco/             # Falco eBPF Runtime Security, kernel-level threat detection
│   ├── velero/            # Velero K3s Disaster Recovery, automated MinIO S3 snapshots
│   ├── wazuh_server/      # Wazuh SIEM/XDR Server (Indexer, Manager, Dashboard) zoptymalizowany pod 4GB RAM
│   └── wazuh_agent/       # Wazuh Agent na węźle K3s (FIM, rootcheck, integracja z SIEM)
├── inventory.ini          # Plik inwentarza hostów (generowany z Terraform lub ręczny)

├── inventory.ini.example  # Wzór pliku inwentarza
├── playbook.yml           # Główny playbook orkiestrujący role
└── README.md
```

## Szybki start

1. **Uzupełnij inwentarz `inventory.ini`:**
   ```ini
   [proxmox_host]
   pve_node ansible_host=192.168.0.200 ansible_user=root

   [k3s_node]
   k8s_node ansible_host=192.168.0.210 ansible_user=root
   ```

2. **Uruchom pełny playbook:**
   ```bash
   ansible-playbook -i inventory.ini playbook.yml
   ```

3. **Uruchamianie z wybranymi tagami / rolami:**
   ```bash
   # Tylko konfiguracja GPU (Proxmox host + LXC):
   ansible-playbook -i inventory.ini playbook.yml --tags "gpu_host,gpu_container"

   # Tylko instalacja K3s:
   ansible-playbook -i inventory.ini playbook.yml --tags "k3s"

   # Tylko konfiguracja GitOps i Argo CD:
   ansible-playbook -i inventory.ini playbook.yml --tags "gitops,argocd"

   # Tylko wdrożenie Wazuh SIEM i agentów:
   ansible-playbook -i inventory.ini playbook.yml --tags "wazuh"

   # Tylko wdrożenie Cilium eBPF CNI, WireGuard i Hubble UI:
   ansible-playbook -i inventory.ini playbook.yml --tags "cilium"

   # Tylko wdrożenie Falco eBPF:
   ansible-playbook -i inventory.ini playbook.yml --tags "falco"

   # Tylko wdrożenie Velero Disaster Recovery:
   ansible-playbook -i inventory.ini playbook.yml --tags "velero"

   ```

## Przekazywanie sekretów

Tokeny Cloudflare oraz dane dostępowe do prywatnego repozytorium GitHub możesz przekazać:
- Przez flagę `-e`:
  ```bash
  ansible-playbook -i inventory.ini playbook.yml \
    -e "cloudflare_tunnel_token=TWOJ_TOKEN" \
    -e "github_repo_username=TWOJ_LOGIN" \
    -e "github_repo_password=TWOJ_PAT"
  ```
- Albo zaszyfrować w pliku za pomocą `ansible-vault`.
