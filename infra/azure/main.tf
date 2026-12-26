data "azurerm_client_config" "current" {}

resource "azurerm_resource_group" "lab" {
  name     = "rg-${local.name_prefix}"
  location = var.location
  tags     = local.common_tags
}

# Container registry — pull auth via managed identity + AcrPull (no admin user / static passwords)
resource "azurerm_container_registry" "acr" {
  name                = replace("${local.name_prefix}acr", "-", "")
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location
  sku                 = "Basic"
  admin_enabled       = false
  tags                = local.common_tags
}

resource "azurerm_key_vault" "kv" {
  name                       = substr("kv${replace(local.name_prefix, "-", "")}", 0, 24)
  location                   = azurerm_resource_group.lab.location
  resource_group_name        = azurerm_resource_group.lab.name
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  soft_delete_retention_days = 7
  purge_protection_enabled   = false
  tags                       = local.common_tags
}

resource "azurerm_user_assigned_identity" "aks" {
  name                = "id-${local.name_prefix}-aks"
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location
  tags                = local.common_tags
}

resource "azurerm_kubernetes_cluster" "aks" {
  name                = "aks-${local.name_prefix}"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  dns_prefix          = local.name_prefix
  tags                = local.common_tags

  default_node_pool {
    name       = "default"
    node_count = var.aks_node_count
    vm_size    = var.aks_vm_size
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.aks.id]
  }

  oidc_issuer_enabled       = true
  workload_identity_enabled = true
}

# Azure: grant the kubelet's managed identity permission to pull from ACR (distinct from AWS IRSA / GCP WI)
resource "azurerm_role_assignment" "aks_acr_pull" {
  scope                = azurerm_container_registry.acr.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_user_assigned_identity.aks.principal_id
}

# Allow AKS identity to pull images (kubelet identity on the cluster)
resource "azurerm_role_assignment" "kubelet_acr_pull" {
  scope                = azurerm_container_registry.acr.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_kubernetes_cluster.aks.kubelet_identity[0].object_id
}

# GitHub Actions OIDC federated credential for ACR push / Azure RM (no static SP secret in repo)
resource "azurerm_user_assigned_identity" "github" {
  count               = var.github_oidc_subject != "" ? 1 : 0
  name                = "id-${local.name_prefix}-github"
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location
  tags                = local.common_tags
}

resource "azurerm_federated_identity_credential" "github" {
  count               = var.github_oidc_subject != "" ? 1 : 0
  name                = "github-${var.env}"
  resource_group_name = azurerm_resource_group.lab.name
  parent_id           = azurerm_user_assigned_identity.github[0].id
  audience            = ["api://AzureADTokenExchange"]
  issuer              = "https://token.actions.githubusercontent.com"
  subject             = var.github_oidc_subject
}

resource "azurerm_role_assignment" "github_acr_push" {
  count                = var.github_oidc_subject != "" ? 1 : 0
  scope                = azurerm_container_registry.acr.id
  role_definition_name = "AcrPush"
  principal_id         = azurerm_user_assigned_identity.github[0].principal_id
}

resource "azurerm_role_assignment" "github_contributor_rg" {
  count                = var.github_oidc_subject != "" ? 1 : 0
  scope                = azurerm_resource_group.lab.id
  role_definition_name = "Contributor"
  principal_id         = azurerm_user_assigned_identity.github[0].principal_id
}