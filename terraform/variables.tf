variable "proxmox_endpoint" {
  type        = string
  description = "Proxmox API endpoint URL"
  default     = "https://192.168.1.2:8006/"
}

variable "proxmox_api_token" {
  type        = string
  description = "Proxmox API token in user@realm!tokenid=secret format"
  sensitive   = true
}

variable "proxmox_ssh_user" {
  type        = string
  description = "SSH user on the Proxmox host for Ansible inventory"
  default     = "root"
}

variable "target_node" {
  type        = string
  description = "Proxmox node name"
  default     = "pve"
}

variable "container_vm_id" {
  type        = number
  description = "VM ID for the K3s cluster LXC container"
  default     = 400
}

variable "container_hostname" {
  type        = string
  description = "Hostname for the K3s cluster LXC container"
  default     = "k8s-platform-01"
}

variable "container_ip" {
  type        = string
  description = "Static IP address for the K3s node (with CIDR mask)"
  default     = "192.168.1.200/24"
}

variable "container_cores" {
  type        = number
  description = "Number of CPU cores allocated to the LXC container"
  default     = 8
}

variable "container_memory" {
  type        = number
  description = "RAM (MB) allocated to the LXC container (26 GB = 26624 MB)"
  default     = 26624
}

variable "container_swap" {
  type        = number
  description = "SWAP memory (MB) allocated to the LXC container"
  default     = 8192
}

variable "container_datastore_id" {
  type        = string
  description = "Proxmox datastore ID for the LXC root disk"
  default     = "local-lvm"
}

variable "container_disk_size" {
  type        = number
  description = "Disk size (GB) allocated to the LXC container"
  default     = 100
}

variable "container_network_bridge" {
  type        = string
  description = "Proxmox network bridge attached to interface eth0"
  default     = "vmbr0"
}

variable "gateway_ip" {
  type        = string
  description = "Default gateway (router IP)"
  default     = "192.168.1.1"
}

variable "debian_template" {
  type        = string
  description = "Debian 13 LXC template file identifier in Proxmox"
  default     = "local:vztmpl/debian-13-standard_13.1-2_amd64.tar.zst"
}

variable "container_root_password" {
  type        = string
  description = "Root password set during LXC container initialization"
  sensitive   = true
}

variable "ssh_public_key" {
  type        = string
  description = "Path to the SSH public key"
  default     = "~/.ssh/id_rsa.pub"
}

variable "ssh_private_key" {
  type        = string
  description = "Path to the SSH private key"
  default     = "~/.ssh/id_rsa"
}

variable "cloudflare_tunnel_token" {
  description = "Cloudflare Tunnel token used by cloudflared run --token"
  type        = string
  sensitive   = true
}

variable "github_repo_url" {
  description = "Git repository URL used by Argo CD"
  type        = string
  default     = "https://github.com/Bmiazek18/Facebook-clone.git"
}

variable "github_repo_username" {
  description = "GitHub username used by Argo CD for private repository access"
  type        = string
}

variable "github_repo_password" {
  description = "GitHub token/PAT used by Argo CD for private repository access"
  type        = string
  sensitive   = true
}

variable "enable_gpu_passthrough" {
  description = "Enable NVIDIA RTX 3070 GPU passthrough to the LXC container and K3s"
  type        = bool
  default     = true
}

variable "proxmox_host_ip" {
  description = "Proxmox host IP address for GPU setup over SSH (optional, defaults to endpoint IP)"
  type        = string
  default     = ""
}

# ==========================================
# Wazuh SIEM & XDR Server (4GB Proxmox LXC)
# ==========================================
variable "enable_wazuh" {
  type        = bool
  description = "Enable dedicated LXC container for the Wazuh SIEM/XDR server"
  default     = true
}

variable "wazuh_vm_id" {
  type        = number
  description = "VM ID for the Wazuh SIEM LXC container"
  default     = 410
}

variable "wazuh_hostname" {
  type        = string
  description = "Hostname for the Wazuh server LXC container"
  default     = "wazuh-siem-01"
}

variable "wazuh_ip" {
  type        = string
  description = "Static IP address for the Wazuh server (with CIDR mask)"
  default     = "192.168.1.210/24"
}

variable "wazuh_cores" {
  type        = number
  description = "Number of CPU cores for the Wazuh container"
  default     = 2
}

variable "wazuh_memory" {
  type        = number
  description = "RAM (MB) allocated to the Wazuh container (4 GB = 4096 MB)"
  default     = 4096
}

variable "wazuh_swap" {
  type        = number
  description = "SWAP memory (MB) allocated to the Wazuh container (4 GB = 4096 MB)"
  default     = 4096
}

variable "wazuh_disk_size" {
  type        = number
  description = "Disk size (GB) allocated to the Wazuh container"
  default     = 40
}
