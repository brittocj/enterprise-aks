resource "azurerm_kubernetes_cluster" "this" {
  name                = var.cluster_name
  location            = var.location
  resource_group_name = var.resource_group_name

  dns_prefix = var.dns_prefix

  kubernetes_version = var.kubernetes_version

  sku_tier = "Free"

  oidc_issuer_enabled       = true
  workload_identity_enabled = true

  default_node_pool {
    name                = "system"
    vm_size             = var.vm_size
    node_count          = var.node_count
    vnet_subnet_id      = var.subnet_id
    type                = "VirtualMachineScaleSets"
    auto_scaling_enabled = false
  }

  identity {
    type = "SystemAssigned"
  }

  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"
    network_policy      = "azure"

    load_balancer_sku = "standard"
    outbound_type     = "loadBalancer"

    service_cidr = "10.200.0.0/16"
    dns_service_ip = "10.200.0.10"
    pod_cidr = "192.168.0.0/16"
  }

  # Use the AKS-managed Application Routing add-on rather than installing
  # the now-retired upstream ingress-nginx Helm chart ourselves.
  # The default controller gets the managed class:
  # webapprouting.kubernetes.azure.com
  web_app_routing {
    dns_zone_ids            = []
    default_nginx_controller = "AnnotationControlled"
  }

  oms_agent {
    log_analytics_workspace_id = var.log_analytics_workspace_id
  }

  tags = var.tags
}
