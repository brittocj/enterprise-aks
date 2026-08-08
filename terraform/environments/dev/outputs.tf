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
    "curl -v http://<INGRESS_PUBLIC_IP>/home",
    "curl -v http://<INGRESS_PUBLIC_IP>/user"
  ]
  description = "Replace <INGRESS_PUBLIC_IP> with the value returned by ingress_ip_command."
}

output "frontend_url" {
  value       = "http://<INGRESS_PUBLIC_IP>/"
  description = "Open the React/Vite dashboard using the public IP returned by ingress_ip_command."
}
