# Enterprise AKS Platform

Terraform-driven Azure AKS platform that provisions the infrastructure, builds the sample applications locally, pushes them to Azure Container Registry (ACR), configures AKS Application Routing, and deploys a Vite/React dashboard plus two Flask APIs.

The public application is designed for:

```text
https://app.brittocj.com
```

Cloudflare owns DNS for the hostname. Azure provides the static public IP and AKS Application Routing provides the managed NGINX ingress.

## Architecture

```text
                         Cloudflare DNS / HTTPS
                                  |
                                  v
                     Static Azure Public IP
                                  |
                                  v
                     Azure Standard Load Balancer
                                  |
                                  v
                  AKS Application Routing NGINX
                                  |
             +--------------------+--------------------+
             |                    |                    |
             | /                  | /home              | /user
             v                    v                    v
       frontend:80         home-service:80       user-service:80
             |                    |                    |
        NGINX :8080          Flask :5000          Flask :5000
             |
       Vite/React SPA
```

The application uses two Kubernetes Ingress resources intentionally:

- `enterprise-frontend` handles `/` and has **no rewrite annotation**. This is important for Vite static assets such as `/assets/index-<hash>.js` and `/assets/index-<hash>.css`.
- `enterprise-api` handles `/home` and `/user` and owns the regex rewrite used by the APIs.

Keeping the frontend and API rewrite rules separate prevents an API `rewrite-target` from rewriting a Vite asset request to `/index.html`. That failure causes browsers to report errors such as:

```text
Expected a JavaScript-or-Wasm module script but the server responded with a MIME type of "text/html"
```

The frontend NGINX configuration also uses:

- `Cache-Control: no-store` for `index.html` and SPA routes so deployments do not pin an old asset manifest.
- Long-lived immutable caching for `/assets/*`, because Vite content-hashes those filenames.
- `try_files ... /index.html` for client-side SPA routing.

## What Terraform provisions

1. Azure Resource Group
2. VNet and AKS subnet
3. AKS-managed node/NIC networking rules
4. Log Analytics workspace
5. Azure Container Registry with admin authentication disabled
6. AKS cluster with Azure CNI Overlay, Standard Load Balancer and Application Routing
7. AKS kubelet identity -> ACR `AcrPull`
8. Terraform caller -> ACR `AcrPush` when local image builds are enabled
9. Static Standard Public IP in the AKS node resource group
10. AKS Application Routing managed NGINX static-IP configuration
11. cert-manager
12. Let's Encrypt HTTP-01 `ClusterIssuer`
13. Separate frontend and API HTTPS Ingress resources
14. Namespace, Deployments and Services for the sample workloads
15. Deployment rollout/readiness checks
16. Non-root containers and Kubernetes health probes

The project deliberately does **not** use `az acr build`. Images are built with the local Docker daemon and pushed with `docker push`. This avoids Azure Container Registry Tasks restrictions such as `TasksOperationsNotAllowed`.

## Applications

The application layer is deployed as three containerized workloads into the `production` namespace: one React/Vite frontend and two Flask backend APIs. Terraform can build and push all three images from the local Docker daemon and then apply their Kubernetes manifests.

### React/Vite frontend

Location:

```text
applications/frontend/
```

The dashboard calls the APIs through the same public hostname:

```text
GET /home
GET /user
```

The frontend container builds the Vite application and serves the resulting static files with NGINX on port `8080`.

### Home API

```text
GET /home
```

Returns the sample home-service response.

### User API

```text
GET /user
```

Returns the sample user-service response.

## Prerequisites

Install and authenticate:

- Azure CLI
- Terraform >= 1.5
- kubectl
- Docker Desktop with Docker Engine running

Authenticate Azure CLI:

```powershell
az login
az account set --subscription "<your-subscription-id>"
```

The identity running Terraform must be allowed to create the resources and assign RBAC roles. `Contributor` by itself does not grant permission to create Azure RBAC role assignments; use an appropriate role-assignment administrator/Owner permission.

## Deploy

```powershell
cd terraform/environments/dev
Copy-Item terraform.tfvars.example terraform.tfvars
```

Set at least:

```hcl
subscription_id = "<your-subscription-id>"
location        = "Central India"
environment     = "dev"

image_tag = "v1"

app_hostname = "app.brittocj.com"

build_and_push_images = true
```

Then:

```powershell
terraform init
terraform validate
terraform plan
terraform apply
```

Terraform will:

1. Create/update Azure infrastructure.
2. Create the static ingress public IP.
3. Configure the managed NGINX Application Routing controller to use that IP.
4. Install cert-manager.
5. Build and push the home, user and frontend images locally to ACR.
6. Apply the Kubernetes workloads.
7. Apply the separate API and frontend HTTPS Ingress resources.
8. Wait for the application deployments to become ready.


## Frontend and backend deployment workflow

There are two supported workflows. **For a first deployment, use the full Terraform workflow.** For an application-only change, keep the existing AKS infrastructure and rerun Terraform so the changed image is rebuilt and the corresponding Deployment is rolled out.

### 1. First deployment: infrastructure + frontend + backend

From the development environment directory:

```powershell
cd terraform/environments/dev
Copy-Item terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars and set subscription_id and app_hostname
terraform init
terraform validate
terraform plan
terraform apply
```

With `build_and_push_images = true`, the apply performs this sequence:

```text
Terraform
  ├─ Azure infrastructure
  ├─ ACR + RBAC
  ├─ AKS + Application Routing
  ├─ Static ingress public IP
  ├─ cert-manager + Let's Encrypt issuer
  ├─ Docker build + push: home-service
  ├─ Docker build + push: user-service
  ├─ Docker build + push: frontend
  └─ kubectl apply + rollout checks
```

### 2. Backend-only update

Change either backend application:

```text
applications/home-service/
applications/user-service/
```

Then run:

```powershell
cd terraform/environments/dev
terraform plan
terraform apply
```

Terraform hashes the backend source files. A changed backend source causes the relevant local Docker image to be rebuilt, pushed to ACR, and the Kubernetes Deployment manifest to be refreshed.

Verify:

```powershell
kubectl rollout status deployment/home-service -n production --timeout=10m
kubectl rollout status deployment/user-service -n production --timeout=10m
kubectl get pods -n production

# Public API checks
curl.exe https://app.brittocj.com/home
curl.exe https://app.brittocj.com/user
```

### 3. Frontend-only update

Change the React/Vite application under:

```text
applications/frontend/
```

For example:

```text
applications/frontend/src/main.jsx
applications/frontend/src/styles.css
applications/frontend/index.html
applications/frontend/nginx.conf
applications/frontend/package.json
```

Then run:

```powershell
cd terraform/environments/dev
terraform plan
terraform apply
```

Terraform hashes the frontend source and Docker/NGINX configuration. A change causes the frontend image to be rebuilt and pushed, followed by a Kubernetes rollout.

Verify:

```powershell
kubectl rollout status deployment/frontend -n production --timeout=10m
kubectl get pods -n production
kubectl get ingress -n production
```

Open:

```text
https://app.brittocj.com
```

The dashboard calls the backend through the same public hostname:

```text
GET https://app.brittocj.com/home
GET https://app.brittocj.com/user
```

### 4. Manual image-only workflow

If you do not want Terraform to build images, set:

```hcl
build_and_push_images = false
```

Build and push the images yourself:

```powershell
az account set --subscription "<your-subscription-id>"
az acr login --name "<acr-name>"

docker build -t <acr-name>.azurecr.io/home-service:v1 ./applications/home-service
docker push <acr-name>.azurecr.io/home-service:v1

docker build -t <acr-name>.azurecr.io/user-service:v1 ./applications/user-service
docker push <acr-name>.azurecr.io/user-service:v1

docker build -t <acr-name>.azurecr.io/frontend:v1 ./applications/frontend
docker push <acr-name>.azurecr.io/frontend:v1
```

Then keep the Terraform `image_tag` aligned with the pushed tag and run `terraform apply` to update the Kubernetes workloads.

### 5. Important: incrementing the image tag

For a production-style release, prefer a new immutable tag rather than repeatedly reusing `v1`:

```hcl
image_tag = "v2"
```

Then:

```powershell
terraform plan
terraform apply
```

The Kubernetes Deployments will reference the new image tag.

## Cloudflare DNS and SSL

Create a Cloudflare `A` record:

```text
Type: A
Name: app
Target: <Terraform ingress_public_ip>
```

If the record is proxied through Cloudflare, use Cloudflare SSL/TLS mode **Full (strict)**.

The Azure side uses a Let's Encrypt certificate for:

```text
app.brittocj.com
```

Check certificate status:

```powershell
kubectl get certificate -n production
kubectl describe certificate -n production app-brittocj-com-tls
```

A healthy certificate shows:

```text
Status: True
Reason: Ready
```

The certificate is renewed by cert-manager before expiry.

## Important: Cloudflare caching after frontend deployments

Vite asset filenames contain content hashes, for example:

```text
/assets/index-fhB2rMPW.js
/assets/index-C96HgH_c.css
```

The frontend NGINX configuration marks these files as immutable and cacheable for a long period. `index.html` is explicitly marked `no-store` so the HTML should always point at the current Vite asset names.

If Cloudflare has cached an incorrect HTML response for a JavaScript URL from an older deployment, purge the affected Cloudflare cache (or purge the zone cache during development) after correcting the deployment.

A JavaScript asset should return:

```text
HTTP/1.1 200 OK
Content-Type: application/javascript
```

It must **not** return:

```text
Content-Type: text/html
```

Useful checks:

```powershell
curl.exe -I "https://app.brittocj.com/"
curl.exe -I "https://app.brittocj.com/assets/<current-vite-js-file>.js"
curl.exe -I "https://app.brittocj.com/home"
curl.exe -I "https://app.brittocj.com/user"
```

To verify the frontend container independently of Cloudflare and ingress:

```powershell
kubectl exec -n production deploy/frontend -- ls -la /usr/share/nginx/html/assets
kubectl exec -n production deploy/frontend -- curl -I http://localhost:8080/assets/<current-vite-js-file>.js
```

The second command should return `Content-Type: application/javascript`.

## Verify the deployment

```powershell
kubectl get pods -n production
kubectl get ingress -n production
kubectl get svc -n app-routing-system nginx -o wide
kubectl get certificate -n production
```

Test the APIs:

```powershell
curl.exe https://app.brittocj.com/home
curl.exe https://app.brittocj.com/user
```

Open:

```text
https://app.brittocj.com
```

The React dashboard should load and display the API responses from both services.

## Terraform image build behavior

When:

```hcl
build_and_push_images = true
```

Terraform performs local builds:

```text
<acr-login-server>/home-service:<image-tag>
<acr-login-server>/user-service:<image-tag>
<acr-login-server>/frontend:<image-tag>
```

The Terraform resources are triggered when the corresponding source files, package/requirements files, Dockerfiles or frontend NGINX configuration changes.

If images are built by CI/CD instead, set:

```hcl
build_and_push_images = false
```

and publish the three images to ACR before applying the Kubernetes workload configuration.

## Kubernetes manifest locations

The source manifests are under:

```text
kubernetes/
├── namespace.yaml
├── home-deployment.yaml
├── user-deployment.yaml
├── frontend-deployment.yaml
├── app-ingress.yaml
├── frontend-ingress.yaml
├── letsencrypt-clusterissuer.yaml
└── nginx-controller.yaml
```

Terraform renders these into:

```text
terraform/environments/dev/.terraform/generated/
```

The generated directory is intentionally ignored by Git.

## Why the Kubernetes provider is not used

The cluster must exist before a Kubernetes API client can be initialized reliably. This example therefore uses Azure CLI and `kubectl` from Terraform after AKS provisioning rather than configuring a Kubernetes provider from an AKS resource in the same apply.

## Static public IP behavior

The ingress IP is an Azure Standard SKU **static** public IP created in the AKS node resource group. The Application Routing NGINX service is configured to use that IP.

A VM/AKS node reboot does not change the static IP. The IP should also remain stable across normal AKS upgrades/reconciliation as long as the public IP resource itself is retained.

Terraform exposes the address as:

```text
ingress_public_ip
```

Use that value for the Cloudflare `A` record.

## Troubleshooting

### ACR `TasksOperationsNotAllowed`

The current project does **not** use `az acr build` / ACR Tasks. Images are built locally with Docker and pushed with `docker push`. If an old configuration reports:

```text
TasksOperationsNotAllowed
```

make sure the current Terraform uses local Docker builds followed by `docker push`.

### Azure CLI says the subscription is not recognized

Run:

```powershell
az account set --subscription "<your-subscription-id>"
az account show
```

The Terraform command strings use the subscription value without embedding extra quote characters in the Azure CLI argument.

### Frontend shows the title but JavaScript fails with MIME type `text/html`

Check the JavaScript response:

```powershell
curl.exe -I "https://app.brittocj.com/assets/<current-js-file>.js"
```

If it is `text/html`, first verify the pod:

```powershell
kubectl exec -n production deploy/frontend -- curl -I http://localhost:8080/assets/<current-js-file>.js
```

If the pod returns `application/javascript` but Cloudflare returns `text/html`, purge the affected Cloudflare cache. The separate frontend Ingress in this version prevents the API regex rewrite from touching `/assets/*` requests.

### Check ingress configuration

```powershell
kubectl describe ingress -n production enterprise-frontend
kubectl describe ingress -n production enterprise-api
```

The frontend ingress must not contain:

```text
nginx.ingress.kubernetes.io/rewrite-target
```

The API ingress should contain the rewrite required by `/home` and `/user`.
