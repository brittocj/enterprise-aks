param(
  [string]$ResourceGroup = "rg-dev-enterprise-aks",
  [string]$ClusterName = "aks-dev-enterprise"
)

$ErrorActionPreference = "Stop"

az aks get-credentials --resource-group $ResourceGroup --name $ClusterName --overwrite-existing

Write-Host "`n=== Nodes ==="
kubectl get nodes -o wide

Write-Host "`n=== Application pods ==="
kubectl get pods -n production -o wide

Write-Host "`n=== Application services ==="
kubectl get svc -n production -o wide

Write-Host "`n=== Ingress ==="
kubectl get ingress -n production -o wide

Write-Host "`n=== Managed NGINX LoadBalancer ==="
kubectl get svc -n app-routing-system nginx -o wide

$ip = kubectl get svc -n app-routing-system nginx -o jsonpath='{.status.loadBalancer.ingress[0].ip}'
if (-not $ip) {
  Write-Warning "The NGINX public IP is not assigned yet. Wait a minute and rerun this script."
  exit 0
}

Write-Host "`nIngress public IP: $ip"
Write-Host "`n=== /home ==="
curl.exe -v --connect-timeout 15 "http://$ip/home"

Write-Host "`n=== /user ==="
curl.exe -v --connect-timeout 15 "http://$ip/user"
