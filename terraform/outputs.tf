output "container_vm_id" {
  description = "ID of the created LXC container"
  value       = proxmox_virtual_environment_container.k3s_cluster.vm_id
}

output "container_ip" {
  description = "IP address of the K3s node"
  value       = split("/", var.container_ip)[0]
}

output "proxmox_host_ip" {
  description = "IP address of the Proxmox host"
  value       = var.proxmox_host_ip != "" ? var.proxmox_host_ip : regex("https?://([^:/]+)", var.proxmox_endpoint)[0]
}

output "ansible_command" {
  description = "Command to run Ansible after Terraform provisioning completes"
  value       = "cd ../ansible && ansible-playbook playbook.yml"
}

output "wazuh_ip" {
  description = "IP address of the Wazuh SIEM server (if enabled)"
  value       = var.enable_wazuh ? split("/", var.wazuh_ip)[0] : "disabled"
}

output "wazuh_dashboard_url" {
  description = "URL for the Wazuh Dashboard Web UI"
  value       = var.enable_wazuh ? "https://${split("/", var.wazuh_ip)[0]}" : "disabled"
}
