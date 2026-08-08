# Enterprise AKS Platform

A Terraform-driven Azure AKS example that provisions the Azure infrastructure **and** deploys the sample workloads in the same `terraform apply`.

## What was fixed

The original project stopped after infrastructure provisioning and required several manual steps. This version adds the missing deployment chain:

1. Azure Resource Group
2. VNet and AKS subnet
3. AKS-managed node/NIC NSG (created by AKS; no customer NSG is attached to the AKS subnet)
4. Log Analytics
5. ACR with admin authentication disabled
6. AKS with Azure CNI Overlay, Standard Load Balancer and Application Routing
7. AKS kubelet → ACR `AcrPull`
8. Terraform caller → ACR build permissions
9. ACR Quick Builds for both sample services
10. AKS Application Routing managed NGINX ingress
11. Namespace, Deployments, Services and Ingress applied automatically
12. Deployment readiness checks
13. Container readiness/liveness probes and non-root containers

The public ingress path is:

```text
Internet
   |
   v
Azure Standard Load Balancer
   |
   v
AKS managed NGINX Application Routing
   |
   +-- /home --> home-service --> Flask :5000
   |
   +-- /user --> user-service --> Flask :5000
```

AKS creates and manages a node/NIC-level NSG in the managed resource group and adds the rules required for Kubernetes LoadBalancer services. A customer-managed NSG attached to the AKS subnet is deliberately not used in this baseline because AKS does not modify customer-managed subnet NSGs. A restrictive subnet NSG can therefore block the LoadBalancer-to-NodePort path even when the AKS-managed NSG is correct.

The project uses the AKS Application Routing add-on instead of installing the upstream `ingress-nginx` Helm chart. The upstream ingress-nginx project reached retirement in March 2026; Microsoft continues support for the AKS managed NGINX add-on through November 2026 while recommending migration toward Gateway API.

---

## Prerequisites

Install and authenticate:

- Azure CLI
- Terraform >= 1.5
- kubectl

No local Docker daemon or Helm installation is required for the default deployment. Images are built remotely by ACR Quick Build using the local application source directory. Azure documents `az acr build` as a command that uploads a local build context, builds it in ACR, tags it and pushes it to the registry.

Authenticate first:

```bash
az login
az account set --subscription "<your-subscription-id>"
```

The identity running Terraform must be able to create the Azure resources and assign RBAC roles. Azure's `Contributor` role alone does **not** allow Azure RBAC role assignments; Owner or an appropriate role-assignment administrator is required.

---

## Deploy

```bash
cd terraform/environments/dev
```

Create your variables file:

```bash
cp terraform.tfvars.example terraform.tfvars
```

Set your subscription:

```hcl
subscription_id = "<your-subscription-id>"
location        = "Central India"
environment     = "dev"

image_tag = "v1"

# true = Terraform builds and pushes the sample applications with ACR Quick Build.
build_and_push_images = true
```

Then:

```bash
terraform init
terraform validate
terraform plan
terraform apply
```

The apply performs the application deployment after AKS is ready.

At the end, Terraform/kubectl prints the ingress address. You can also run:

```bash
kubectl get ingress -n production
kubectl get svc -n app-routing-system nginx -o wide
```

Test:

```bash
curl http://<EXTERNAL-IP>/home
curl http://<EXTERNAL-IP>/user
```

Expected responses:

```json
{"service":"home-service","status":"running"}
```

and:

```json
{"service":"user-service","status":"running"}
```

---

## Terraform deployment phases

### Phase 1 — Azure

Terraform creates:

- Resource group
- VNet
- AKS subnet
- Application Gateway, private endpoint and management subnets (reserved for future use)
- AKS subnet NSG
- Log Analytics
- ACR
- AKS

### Phase 2 — RBAC

Terraform grants:

```text
AKS kubelet identity
        |
        +---- AcrPull ----> ACR
```

For the optional Terraform image-build phase, the Terraform caller receives:

```text
Terraform caller
        |
        +---- AcrPush ----------------------------> ACR
        |
        +---- Container Registry Tasks Contributor -> ACR
```

The ACR remains `admin_enabled = false`.

Microsoft recommends managed identity/RBAC for AKS image pulls and documents `AcrPull` on the kubelet identity as the standard pattern.

### Phase 3 — Application images

When:

```hcl
build_and_push_images = true
```

Terraform runs:

```bash
az acr build ... applications/home-service
az acr build ... applications/user-service
```

The build resources are triggered again when the application source, requirements or Dockerfile changes.

If images are built by an external CI/CD pipeline instead, set:

```hcl
build_and_push_images = false
```

and publish:

```text
<acr-login-server>/home-service:<image-tag>
<acr-login-server>/user-service:<image-tag>
```

before applying the Kubernetes workload phase.

### Phase 4 — Kubernetes

Terraform uses Azure CLI to obtain AKS credentials and then applies the rendered manifests.

This avoids initializing a Kubernetes Terraform provider before the AKS API exists. HashiCorp specifically warns that configuring a Kubernetes provider from a managed-cluster resource in the same apply can be unreliable and recommends separate applies for that pattern.

The managed Application Routing add-on provides the ingress class:

```text
webapprouting.kubernetes.azure.com
```

The repository's Ingress uses that class.

---

## Why the previous `curl` timed out

The previous deployment attached a customer-managed NSG named `nsg-vnet-dev-enterprise-aks` to the AKS subnet. The AKS cluster also created its own managed NSG named similar to `aks-agentpool-<id>-nsg` in the `MC_*` resource group. Both NSGs are evaluated for traffic to the nodes.

AKS manages the NIC-level NSG and dynamically creates the rules required for the NGINX LoadBalancer service, including its NodePorts. AKS does **not** modify a customer-managed subnet NSG. Therefore the subnet-level NSG was left with the default `DenyAllInbound` rule and the public IP timed out.

The corrected networking module removes the customer-managed NSG/route-table association from the AKS subnet. This leaves the AKS-managed NSG responsible for the dynamic LoadBalancer rules instead of trying to predict the managed NGINX NodePorts in Terraform.

After applying the corrected code, verify:

```bash
kubectl get svc -n app-routing-system nginx -o wide
kubectl get ingress -n production -o wide
curl -v http://<EXTERNAL-IP>/home
curl -v http://<EXTERNAL-IP>/user
```

The expected ingress service is `app-routing-system/nginx`, with `TYPE=LoadBalancer`. Microsoft documents this managed Application Routing NGINX service and its public IP retrieval command in the AKS Application Routing documentation.

---

## Where the application YAML files are

The source Kubernetes YAML files are **not** under `applications/`. They are here:

```text
kubernetes/
├── namespace.yaml
├── home-deployment.yaml
├── user-deployment.yaml
└── ingress.yaml
```

The `applications/` directory contains the application source code and Dockerfiles:

```text
applications/
├── home-service/
│   ├── app.py
│   ├── requirements.txt
│   └── Dockerfile
└── user-service/
    ├── app.py
    ├── requirements.txt
    └── Dockerfile
```

Terraform renders the Kubernetes templates to `terraform/environments/dev/.terraform/generated/` during `terraform apply`; that generated directory does not exist until Terraform runs.

## Repository layout

```text
enterprise-aks-platform/
├── applications/
│   ├── home-service/
│   └── user-service/
├── kubernetes/
│   ├── namespace.yaml
│   ├── home-deployment.yaml
│   ├── user-deployment.yaml
│   └── ingress.yaml
├── terraform/
│   ├── environments/
│   │   └── dev/
│   └── modules/
│       ├── resource-group/
│       ├── networking/
│       ├── loganalytics/
│       ├── acr/
│       └── aks/
├── docs/
└── README.md
```

---

## Important security/state notes

Do not commit:

```text
terraform.tfvars
*.tfstate
*.tfstate.*
.terraform/
```

Terraform state can contain infrastructure metadata and, depending on configuration, sensitive values. The repository's `.gitignore` now explicitly excludes environment-specific variable files and Terraform state.

For shared or production use, bootstrap an Azure Storage backend separately and configure the `azurerm` backend before initializing the environment.

---

## Clean first deployment

This ZIP is intended for a fresh deployment. It deliberately excludes the local `.terraform/` provider cache and any Terraform state. Do not copy an old `terraform.tfstate` into this project.

From `terraform/environments/dev`:

```powershell
terraform init
terraform validate
terraform plan
terraform apply
```

The included `terraform.tfvars` contains the subscription ID supplied for this environment. Keep that file local and do not commit it.

After apply, run:

```powershell
..\..\..\scripts\verify.ps1
```

If the public IP is still empty, rerun the verification script after the Azure Load Balancer has finished provisioning.

## Production improvements still recommended

This implementation is intended to be a working end-to-end dev platform, not a finished enterprise production landing zone.

Recommended next steps:

- Azure Storage remote Terraform state
- Azure Key Vault + Workload Identity
- Private ACR + Private DNS
- Private AKS API or authorized API-server IP ranges
- NAT Gateway or controlled Azure Firewall egress
- TLS certificates
- DNS
- Azure Monitor alerts
- Microsoft Defender for Containers
- Image vulnerability scanning
- Pod Security Admission
- Network Policies
- Gateway API migration before managed NGINX support ends
- CI/CD replacing Terraform local-exec image builds
- Separate test/prod environments
- Approval gates and policy-as-code

For production ingress, Microsoft now recommends planning migration toward Gateway API as the long-term direction for AKS application routing.

---

## Destroy

```bash
terraform destroy
```

This deletes the Azure infrastructure managed by this environment. Container images in the ACR and all application workloads are also removed with the registry/cluster.


## React/Vite frontend

The corrected project now includes a Vite + React dashboard at:

```text
applications/frontend/
```

Terraform builds the frontend image in ACR, deploys two frontend replicas to AKS, and exposes it at `/` through a separate managed-Application-Routing Ingress. The existing API Ingress keeps `/home` and `/user` for the Flask services.

The browser therefore calls the APIs with same-origin URLs:

```text
GET /home
GET /user
```

No CORS configuration is required because the frontend and APIs use the same public origin.

After `terraform apply`:

```bash
kubectl get pods -n production
kubectl get ingress -n production
kubectl get svc -n app-routing-system nginx -o wide
```

Then open:

```text
http://<INGRESS_PUBLIC_IP>/
```

The dashboard displays the JSON responses from both services and provides a Refresh button for each API.

## Local Docker image publishing

The Terraform dev environment publishes the sample images with the local Docker daemon and `docker push` rather than `az acr build`. This avoids Azure Container Registry Tasks, which can be disabled by subscription policy (`TasksOperationsNotAllowed`).

Prerequisites on the machine running `terraform apply`:

- Azure CLI authenticated with access to the target subscription
- Docker Desktop running
- `kubectl` installed and available on PATH
- Terraform installed
- The Terraform caller has `AcrPush` permission on the ACR (the configuration creates this role assignment when `build_and_push_images=true`)

The image flow is:

1. Terraform creates ACR.
2. Terraform grants the current Azure CLI identity `AcrPush`.
3. Terraform waits for RBAC propagation.
4. Terraform runs `az acr login`.
5. Docker builds each image locally.
6. Docker pushes the image to `<acr>.azurecr.io`.
7. AKS pulls the images using the kubelet identity's `AcrPull` role.
