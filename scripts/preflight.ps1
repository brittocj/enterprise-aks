$ErrorActionPreference = "Stop"

Write-Host "Checking Azure CLI..."
az version | Out-Null
if ($LASTEXITCODE -ne 0) { throw "Azure CLI is not installed or not available on PATH." }

Write-Host "Checking Azure login..."
az account show -o none
if ($LASTEXITCODE -ne 0) { throw "Azure CLI is not authenticated. Run: az login" }

Write-Host "Checking Docker..."
docker version | Out-Null
if ($LASTEXITCODE -ne 0) { throw "Docker is not installed/running. Start Docker Desktop before terraform apply." }

Write-Host "Preflight checks passed."
