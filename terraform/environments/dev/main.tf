data "azurerm_client_config" "current" {}

module "resource_group" {
  source = "../../modules/resource-group"

  name     = "rg-${var.environment}-${local.prefix}"
  location = var.location
  tags     = local.tags
}

module "networking" {
  source = "../../modules/networking"

  resource_group_name = module.resource_group.name
  location            = var.location

  vnet_name     = "vnet-${var.environment}-enterprise-aks"
  address_space = ["10.100.0.0/16"]

  tags = local.tags
}

module "loganalytics" {
  source = "../../modules/loganalytics"

  resource_group_name = module.resource_group.name
  location            = var.location

  workspace_name = "law-${var.environment}-enterprise-aks"

  tags = local.tags
}

module "acr" {
  source = "../../modules/acr"

  resource_group_name = module.resource_group.name
  location            = var.location

  # Must be globally unique and 5-50 lowercase alphanumeric characters.
  acr_name = "acr${replace(substr(var.subscription_id, 0, 8), "-", "")}dev01"

  tags = local.tags
}

module "aks" {
  source = "../../modules/aks"

  resource_group_name = module.resource_group.name
  location            = var.location

  cluster_name = "aks-dev-enterprise"
  dns_prefix   = "aksdev"

  subnet_id = module.networking.aks_subnet_id

  log_analytics_workspace_id = module.loganalytics.id

  kubernetes_version = null
  node_count         = 2
  vm_size            = "Standard_B2s_v2"

  tags = local.tags
}

# AKS nodes use the kubelet managed identity to pull from ACR.
resource "azurerm_role_assignment" "aks_acr_pull" {
  scope                            = module.acr.id
  role_definition_name             = "AcrPull"
  principal_id                     = module.aks.kubelet_identity_object_id
  skip_service_principal_aad_check = true

  depends_on = [
    module.aks,
    module.acr
  ]
}

# The Terraform caller needs AcrPush to publish images from the local Docker
# daemon. This intentionally avoids Azure Container Registry Tasks (`az acr build`),
# which may be disabled by subscription policy.
resource "azurerm_role_assignment" "terraform_acr_push" {
  count = var.build_and_push_images ? 1 : 0

  scope                = module.acr.id
  role_definition_name = "AcrPush"
  principal_id         = data.azurerm_client_config.current.object_id

  depends_on = [module.acr]
}

resource "time_sleep" "acr_rbac_propagation" {
  count = var.build_and_push_images ? 1 : 0

  create_duration = "30s"

  depends_on = [
    azurerm_role_assignment.terraform_acr_push
  ]
}

resource "terraform_data" "home_image" {
  count = var.build_and_push_images ? 1 : 0

  triggers_replace = [
    filesha256("${path.root}/../../../applications/home-service/app.py"),
    filesha256("${path.root}/../../../applications/home-service/requirements.txt"),
    filesha256("${path.root}/../../../applications/home-service/Dockerfile")
  ]

  provisioner "local-exec" {
    interpreter = ["PowerShell", "-Command"]

    command = <<-EOT
      $ErrorActionPreference = "Stop"
      $subscription = '${var.subscription_id}'
      $registry = '${module.acr.name}'
      $image = 'home-service:${var.image_tag}'
      $context = '${abspath("${path.root}/../../../applications/home-service")}'

      $fullImage = "$registry.azurecr.io/$image"
      Write-Host "Building $fullImage locally and pushing to ACR $registry"

      az account set --subscription $subscription
      if ($LASTEXITCODE -ne 0) { throw "Unable to select Azure subscription $subscription" }

      az acr show --name $registry --subscription $subscription --output none
      if ($LASTEXITCODE -ne 0) { throw "ACR $registry was not found" }

      az acr login --name $registry --subscription $subscription
      if ($LASTEXITCODE -ne 0) { throw "Unable to authenticate Docker to ACR $registry" }

      docker build --tag $fullImage $context
      if ($LASTEXITCODE -ne 0) { throw "Docker build failed for $image" }

      docker push $fullImage
      if ($LASTEXITCODE -ne 0) { throw "Docker push failed for $fullImage" }
    EOT
  }

  depends_on = [
    time_sleep.acr_rbac_propagation
  ]
}

resource "terraform_data" "user_image" {
  count = var.build_and_push_images ? 1 : 0

  triggers_replace = [
    filesha256("${path.root}/../../../applications/user-service/app.py"),
    filesha256("${path.root}/../../../applications/user-service/requirements.txt"),
    filesha256("${path.root}/../../../applications/user-service/Dockerfile")
  ]

  provisioner "local-exec" {
    interpreter = ["PowerShell", "-Command"]

    command = <<-EOT
      $ErrorActionPreference = "Stop"
      $subscription = '${var.subscription_id}'
      $registry = '${module.acr.name}'
      $image = 'user-service:${var.image_tag}'
      $context = '${abspath("${path.root}/../../../applications/user-service")}'

      $fullImage = "$registry.azurecr.io/$image"
      Write-Host "Building $fullImage locally and pushing to ACR $registry"

      az account set --subscription $subscription
      if ($LASTEXITCODE -ne 0) { throw "Unable to select Azure subscription $subscription" }

      az acr show --name $registry --subscription $subscription --output none
      if ($LASTEXITCODE -ne 0) { throw "ACR $registry was not found" }

      az acr login --name $registry --subscription $subscription
      if ($LASTEXITCODE -ne 0) { throw "Unable to authenticate Docker to ACR $registry" }

      docker build --tag $fullImage $context
      if ($LASTEXITCODE -ne 0) { throw "Docker build failed for $image" }

      docker push $fullImage
      if ($LASTEXITCODE -ne 0) { throw "Docker push failed for $fullImage" }
    EOT
  }

  depends_on = [
    time_sleep.acr_rbac_propagation
  ]
}

resource "terraform_data" "frontend_image" {
  count = var.build_and_push_images ? 1 : 0

  triggers_replace = [
    filesha256("${path.root}/../../../applications/frontend/package.json"),
    filesha256("${path.root}/../../../applications/frontend/index.html"),
    filesha256("${path.root}/../../../applications/frontend/src/main.jsx"),
    filesha256("${path.root}/../../../applications/frontend/src/styles.css"),
    filesha256("${path.root}/../../../applications/frontend/Dockerfile"),
    filesha256("${path.root}/../../../applications/frontend/nginx.conf")
  ]

  provisioner "local-exec" {
    interpreter = ["PowerShell", "-Command"]

    command = <<-EOT
      $ErrorActionPreference = "Stop"
      $subscription = '${var.subscription_id}'
      $registry = '${module.acr.name}'
      $image = 'frontend:${var.image_tag}'
      $context = '${abspath("${path.root}/../../../applications/frontend")}'

      $fullImage = "$registry.azurecr.io/$image"
      Write-Host "Building $fullImage locally and pushing to ACR $registry"

      az account set --subscription $subscription
      if ($LASTEXITCODE -ne 0) { throw "Unable to select Azure subscription $subscription" }

      az acr show --name $registry --subscription $subscription --output none
      if ($LASTEXITCODE -ne 0) { throw "ACR $registry was not found" }

      az acr login --name $registry --subscription $subscription
      if ($LASTEXITCODE -ne 0) { throw "Unable to authenticate Docker to ACR $registry" }

      docker build --tag $fullImage $context
      if ($LASTEXITCODE -ne 0) { throw "Docker build failed for $image" }

      docker push $fullImage
      if ($LASTEXITCODE -ne 0) { throw "Docker push failed for $fullImage" }
    EOT
  }

  depends_on = [
    time_sleep.acr_rbac_propagation
  ]
}

# The Kubernetes provider is deliberately not used here. The cluster must exist
# before a Kubernetes API client can be initialized reliably. Terraform therefore
# runs kubectl only after AKS provisioning has completed.
resource "local_file" "namespace_manifest" {
  filename = "${path.root}/.terraform/generated/namespace.yaml"
  content  = file("${path.root}/../../../kubernetes/namespace.yaml")
}

resource "local_file" "home_manifest" {
  filename = "${path.root}/.terraform/generated/home-deployment.yaml"

  content = templatefile("${path.root}/../../../kubernetes/home-deployment.yaml", {
    acr_login_server = module.acr.login_server
    image_tag        = var.image_tag
    source_hash      = local.home_source_hash
  })
}

resource "local_file" "user_manifest" {
  filename = "${path.root}/.terraform/generated/user-deployment.yaml"

  content = templatefile("${path.root}/../../../kubernetes/user-deployment.yaml", {
    acr_login_server = module.acr.login_server
    image_tag        = var.image_tag
    source_hash      = local.user_source_hash
  })
}

resource "local_file" "frontend_manifest" {
  filename = "${path.root}/.terraform/generated/frontend-deployment.yaml"

  content = templatefile("${path.root}/../../../kubernetes/frontend-deployment.yaml", {
    acr_login_server = module.acr.login_server
    image_tag        = var.image_tag
    source_hash      = local.frontend_source_hash
  })
}

resource "local_file" "frontend_ingress_manifest" {
  filename = "${path.root}/.terraform/generated/frontend-ingress.yaml"

  content = templatefile("${path.root}/../../../kubernetes/frontend-ingress.yaml", {
    ingress_class = "webapprouting.kubernetes.azure.com"
  })
}

resource "local_file" "ingress_manifest" {
  filename = "${path.root}/.terraform/generated/ingress.yaml"

  content = templatefile("${path.root}/../../../kubernetes/ingress.yaml", {
    ingress_class = "webapprouting.kubernetes.azure.com"
  })
}

resource "terraform_data" "kubernetes_workloads" {
  triggers_replace = [
    module.aks.id,
    module.acr.login_server,
    var.image_tag,
    local_file.namespace_manifest.content_sha256,
    local_file.home_manifest.content_sha256,
    local_file.user_manifest.content_sha256,
    local_file.frontend_manifest.content_sha256,
    local_file.ingress_manifest.content_sha256,
    local_file.frontend_ingress_manifest.content_sha256
  ]

  provisioner "local-exec" {
    working_dir = path.root
    interpreter = ["PowerShell", "-Command"]

    command = <<-EOT
      $ErrorActionPreference = "Stop"
      $subscription = '${var.subscription_id}'
      $resourceGroup = '${module.resource_group.name}'
      $cluster = '${module.aks.name}'

      Write-Host "Getting AKS credentials for $cluster in subscription $subscription"
      az aks get-credentials --subscription $subscription --resource-group $resourceGroup --name $cluster --overwrite-existing
      if ($LASTEXITCODE -ne 0) { throw "Unable to get AKS credentials" }

      kubectl apply -f '${local_file.namespace_manifest.filename}'
      if ($LASTEXITCODE -ne 0) { throw "Failed to apply namespace manifest" }

      kubectl apply -f '${local_file.home_manifest.filename}'
      if ($LASTEXITCODE -ne 0) { throw "Failed to apply home-service manifest" }

      kubectl apply -f '${local_file.user_manifest.filename}'
      if ($LASTEXITCODE -ne 0) { throw "Failed to apply user-service manifest" }

      kubectl apply -f '${local_file.frontend_manifest.filename}'
      if ($LASTEXITCODE -ne 0) { throw "Failed to apply frontend manifest" }

      kubectl apply -f '${local_file.ingress_manifest.filename}'
      if ($LASTEXITCODE -ne 0) { throw "Failed to apply API ingress manifest" }

      kubectl apply -f '${local_file.frontend_ingress_manifest.filename}'
      if ($LASTEXITCODE -ne 0) { throw "Failed to apply frontend ingress manifest" }

      kubectl rollout status deployment/home-service -n production --timeout=10m
      if ($LASTEXITCODE -ne 0) { throw "home-service rollout failed" }

      kubectl rollout status deployment/user-service -n production --timeout=10m
      if ($LASTEXITCODE -ne 0) { throw "user-service rollout failed" }

      kubectl rollout status deployment/frontend -n production --timeout=10m
      if ($LASTEXITCODE -ne 0) { throw "frontend rollout failed" }

      kubectl get pods -n production
      kubectl get ingress -n production
      kubectl get svc -n app-routing-system nginx -o wide
    EOT
  }

  depends_on = [
    module.aks,
    azurerm_role_assignment.aks_acr_pull,
    terraform_data.home_image,
    terraform_data.user_image,
    terraform_data.frontend_image,
    local_file.namespace_manifest,
    local_file.home_manifest,
    local_file.user_manifest,
    local_file.frontend_manifest,
    local_file.ingress_manifest,
    local_file.frontend_ingress_manifest
  ]
}
