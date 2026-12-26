output "resource_group_name" {
  value = azurerm_resource_group.lab.name
}

output "acr_login_server" {
  value = azurerm_container_registry.acr.login_server
}

output "acr_name" {
  value = azurerm_container_registry.acr.name
}

output "aks_name" {
  value = azurerm_kubernetes_cluster.aks.name
}

output "aks_oidc_issuer_url" {
  value = azurerm_kubernetes_cluster.aks.oidc_issuer_url
}

output "github_client_id" {
  value       = try(azurerm_user_assigned_identity.github[0].client_id, null)
  description = "Set as AZURE_CLIENT_ID in GitHub Environment secrets/vars when using UAMI for OIDC"
}

output "key_vault_uri" {
  value = azurerm_key_vault.kv.vault_uri
}

output "lab_name_prefix" {
  value = local.name_prefix
}