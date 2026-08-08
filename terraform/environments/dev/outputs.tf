output "resource_group_name" {
  value = module.resource_group.name
}

output "log_analytics_workspace_id" {
  value = module.loganalytics.id
}

output "acr_login_server" {
  value = module.acr.login_server
}

output "aks_name" {
  value = module.aks.name
}

output "kubernetes_ingress_class" {
  value = "webapprouting.kubernetes.azure.com"
}

output "ingress_ip_command" {
  value       = "kubectl get service -n app-routing-system nginx -o jsonpath='{.status.loadBalancer.ingress[0].ip}'"
  description = "Run this command to retrieve the public IP of the managed NGINX ingress controller."
}

output "application_test_commands" {
  value = [
    "curl -v https://${var.app_hostname}/home",
    "curl -v https://${var.app_hostname}/user"
  ]
  description = "HTTPS API test commands for the configured application hostname."
}

output "ingress_public_ip" {
  value       = azurerm_public_ip.ingress.ip_address
  description = "Static public IPv4 address used by the managed NGINX ingress controller. Point Cloudflare app.brittocj.com to this address."
}

output "frontend_url" {
  value       = "https://${var.app_hostname}/"
  description = "HTTPS URL for the React/Vite dashboard."
}

output "api_urls" {
  value = [
    "https://${var.app_hostname}/home",
    "https://${var.app_hostname}/user"
  ]
  description = "HTTPS endpoints exposed through the same ingress."
}
