# Kubernetes manifests

These are the Kubernetes application manifests used by Terraform.

- `namespace.yaml` — creates the `production` namespace.
- `home-deployment.yaml` — Deployment + ClusterIP Service for `home-service`.
- `user-deployment.yaml` — Deployment + ClusterIP Service for `user-service`.
- `ingress.yaml` — public HTTP routing through the AKS Application Routing NGINX controller.

Terraform reads these files from `terraform/environments/dev/main.tf`, renders the ACR/image values, writes generated copies under `terraform/environments/dev/.terraform/generated/`, and applies those generated files after AKS is ready.

The source YAML files are **not** under `applications/`. The `applications/` directory contains only the Flask source, requirements and Dockerfiles used to build the images.
