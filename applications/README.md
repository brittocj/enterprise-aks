# Applications

This directory contains the containerized application workloads deployed to AKS by Terraform.

- `home-service/` — Flask API listening on port 5000 and exposed publicly as `GET /home`.
- `user-service/` — Flask API listening on port 5000 and exposed publicly as `GET /user`.
- `frontend/` — React + Vite single-page application built with Node and served by unprivileged NGINX on port 8080.

## Build and deployment

The normal deployment path is from `terraform/environments/dev` with:

```powershell
terraform plan
terraform apply
```

When `build_and_push_images = true`, Terraform detects changes using source-file hashes, builds the changed application with the local Docker daemon, pushes the image to Azure Container Registry, and applies the corresponding Kubernetes Deployment.

For the frontend, the Vite build creates content-hashed files under `dist/assets/`. NGINX serves those assets directly and uses `index.html` as the SPA fallback. The frontend calls `/home` and `/user` on the same hostname, so no browser CORS configuration is required.

Kubernetes manifests are in the repository-level `kubernetes/` directory.
