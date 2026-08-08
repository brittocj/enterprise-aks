# Scripts

- `verify.ps1` verifies AKS, Application Routing, ingress and the public endpoints.

Terraform builds the application images directly with Azure CLI using a Windows PowerShell `local-exec` provisioner. No separate image-build script is required.
