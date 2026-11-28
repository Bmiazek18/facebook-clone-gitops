#!/usr/bin/env bash
set -eo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TERRAFORM_DIR="$SCRIPT_DIR/terraform"
ANSIBLE_DIR="$SCRIPT_DIR/ansible"

echo "================================================================="
echo "        🚀 Homelab Enterprise Infrastructure Deployer            "
echo "================================================================="

# 1. Walidacja zależności
command -v terraform >/dev/null 2>&1 || { echo "❌ Błąd: Terraform nie jest zainstalowany."; exit 1; }
command -v ansible-playbook >/dev/null 2>&1 || { echo "❌ Błąd: Ansible nie jest zainstalowane."; exit 1; }

# 2. Prowizjonowanie infrastruktury (Terraform)
echo ""
echo "📦 [1/3] Uruchamianie Terraform (Prowizjonowanie LXC / VM na Proxmox)..."
cd "$TERRAFORM_DIR"
terraform init
terraform apply -auto-approve

# 3. Odczytanie parametrów z Terraform (ścisła walidacja bez cichych fallbacków)
CONTAINER_IP=$(terraform output -raw container_ip 2>/dev/null || true)
if [ -z "$CONTAINER_IP" ]; then
  echo "❌ Błąd: Brak zdefiniowanego container_ip w wyjściu Terraform. Przerywam deployment (brak cichych fallbacków)."
  exit 1
fi
WAZUH_IP=$(terraform output -raw wazuh_ip 2>/dev/null || true)
echo "✅ Węzeł K3s utworzony z adresem IP: $CONTAINER_IP"
if [ -n "$WAZUH_IP" ] && [ "$WAZUH_IP" != "disabled" ]; then
  echo "✅ Węzeł Wazuh SIEM utworzony z adresem IP: $WAZUH_IP"
fi

# 4. Oczekiwanie na gotowość SSH
echo ""
echo "⏳ [2/3] Oczekiwanie na dostępność portu SSH dla węzłów..."
for i in {1..30}; do
  if nc -z -w 2 "$CONTAINER_IP" 22 2>/dev/null; then
    echo "✅ Port SSH węzła K3s ($CONTAINER_IP:22) jest otwarty i odpowiada!"
    break
  fi
  echo "   ...oczekiwanie na SSH K3s ($i/30)"
  sleep 2
done

if [ -n "$WAZUH_IP" ] && [ "$WAZUH_IP" != "disabled" ]; then
  for i in {1..30}; do
    if nc -z -w 2 "$WAZUH_IP" 22 2>/dev/null; then
      echo "✅ Port SSH węzła Wazuh ($WAZUH_IP:22) jest otwarty i odpowiada!"
      break
    fi
    echo "   ...oczekiwanie na SSH Wazuh ($i/30)"
    sleep 2
  done
fi

# 5. Konfiguracja systemu OS, GPU i K3s (Ansible)
echo ""
echo "⚙️ [3/3] Uruchamianie Ansible Playbook..."
cd "$ANSIBLE_DIR"
export ANSIBLE_HOST_KEY_CHECKING=False
ansible-playbook -i inventory.ini playbook.yml

echo ""
echo "================================================================="
echo "  🎉 Sukces! Środowisko K3s, GPU, Wazuh SIEM i GitOps gotowe."
if [ -n "$WAZUH_IP" ] && [ "$WAZUH_IP" != "disabled" ]; then
  echo "  🛡️ Wazuh SIEM Dashboard: https://$WAZUH_IP"
  echo "     (Hasła wygenerowane na węźle w: /root/wazuh-passwords.txt)"
fi
echo "================================================================="
