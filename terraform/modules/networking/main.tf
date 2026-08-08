resource "azurerm_virtual_network" "this" {
  name                = var.vnet_name
  location            = var.location
  resource_group_name = var.resource_group_name
  address_space       = var.address_space

  tags = var.tags
}

resource "azurerm_subnet" "aks" {
  name                 = "snet-aks"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = ["10.100.1.0/24"]
}

resource "azurerm_subnet" "appgw" {
  name                 = "snet-appgateway"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = ["10.100.2.0/24"]
}

resource "azurerm_subnet" "private_endpoint" {
  name                 = "snet-private-endpoint"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = ["10.100.3.0/24"]
}

resource "azurerm_subnet" "management" {
  name                 = "snet-management"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = ["10.100.4.0/24"]
}

# IMPORTANT:
# Do not create or attach a customer-managed NSG to the AKS node subnet in this baseline.
# AKS creates and manages the NIC-level NSG in the managed node resource group
# and dynamically adds the rules required for LoadBalancer services/NodePorts.
# A customer-managed subnet NSG is NOT modified by AKS. If it contains the
# default DenyAllInbound rule without matching LoadBalancer/NodePort rules, it
# can silently block an otherwise healthy Azure Standard Load Balancer.
#
# This is the reason the previous deployment showed two NSGs and the public
# ingress IP timed out. The AKS-managed NSG should remain under AKS control.
# If additional subnet-level isolation is required later, use dedicated NSGs
# per subnet and explicitly account for AKS service NodePorts and health probes.
