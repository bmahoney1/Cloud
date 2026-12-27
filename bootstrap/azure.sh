#!/usr/bin/env bash
# One-time Azure setup. Usage: bash bootstrap/azure.sh   (after: az login, gh auth login)
source "$(dirname "$0")/common.sh"

LOCATION="${AZURE_LOCATION:-eastus}"
ENVIRONMENT="azure-$ENV_NAME"
STATE_RG="tfstate-rg"
IDENTITY="id-github-multicloudlab-$ENV_NAME"

need az azure-cli
SUBSCRIPTION_ID="$(az account show --query id -o tsv)" || die "Not logged in to Azure. Run: az login"
SUBSCRIPTION_NAME="$(az account show --query name -o tsv)"
TENANT_ID="$(az account show --query tenantId -o tsv)"
load_github
confirm "Azure subscription '$SUBSCRIPTION_NAME' ($SUBSCRIPTION_ID), region $LOCATION"

say "Turning on the Azure services this project uses (can take a few minutes)"
for namespace in Microsoft.ContainerService Microsoft.ContainerRegistry Microsoft.Compute \
  Microsoft.Network Microsoft.ManagedIdentity Microsoft.Storage; do
  echo "  $namespace"
  az provider register --namespace "$namespace" --wait
done

say "Finding a VM size your subscription can use in $LOCATION"
VM_SIZE="${AKS_VM_SIZE:-}"
if [[ -z "$VM_SIZE" ]]; then
  available="$(az vm list-skus --location "$LOCATION" --size Standard_D2 --resource-type virtualMachines \
    --query "[?length(restrictions[?type=='Location'])==\`0\`].name" -o tsv)"
  for size in Standard_D2s_v5 Standard_D2as_v5 Standard_D2s_v6 Standard_D2as_v6 Standard_D2ds_v5; do
    if grep -qx "$size" <<<"$available"; then
      VM_SIZE="$size"
      break
    fi
  done
fi
[[ -n "$VM_SIZE" ]] || die "No suitable VM size in $LOCATION. Try: AZURE_LOCATION=eastus2 bash bootstrap/azure.sh"
echo "  using $VM_SIZE"

# Storage account names are globally unique
STORAGE="tfstate$(tr -d '-' <<<"$SUBSCRIPTION_ID" | cut -c1-12)"
say "Terraform state storage: $STORAGE"
az group show -n "$STATE_RG" >/dev/null 2>&1 || az group create -n "$STATE_RG" -l "$LOCATION" >/dev/null
az storage account show -n "$STORAGE" -g "$STATE_RG" >/dev/null 2>&1 ||
  az storage account create -n "$STORAGE" -g "$STATE_RG" -l "$LOCATION" --sku Standard_LRS \
    --min-tls-version TLS1_2 --allow-blob-public-access false >/dev/null
az storage container-rm create --storage-account "$STORAGE" -g "$STATE_RG" --name tfstate >/dev/null
STORAGE_ID="$(az storage account show -n "$STORAGE" -g "$STATE_RG" --query id -o tsv)"

say "Identity for GitHub Actions: $IDENTITY"
az identity create -g "$STATE_RG" -n "$IDENTITY" -l "$LOCATION" >/dev/null
CLIENT_ID="$(az identity show -g "$STATE_RG" -n "$IDENTITY" --query clientId -o tsv)"
PRINCIPAL_ID="$(az identity show -g "$STATE_RG" -n "$IDENTITY" --query principalId -o tsv)"
az identity federated-credential create --name "github-$ENV_NAME" --identity-name "$IDENTITY" -g "$STATE_RG" \
  --issuer https://token.actions.githubusercontent.com \
  --subject "$OIDC_PREFIX:environment:$ENVIRONMENT" \
  --audiences api://AzureADTokenExchange >/dev/null

assign_role() { # role, scope
  local existing
  existing="$(az role assignment list --scope "$2" \
    --query "[?principalId=='$PRINCIPAL_ID' && roleDefinitionName=='$1'] | [0].id" -o tsv)"
  [[ -n "$existing" ]] && return 0
  retry az role assignment create --assignee-object-id "$PRINCIPAL_ID" \
    --assignee-principal-type ServicePrincipal --role "$1" --scope "$2" --output none
}

say "Permissions"
assign_role "Contributor" "/subscriptions/$SUBSCRIPTION_ID"
assign_role "Role Based Access Control Administrator" "/subscriptions/$SUBSCRIPTION_ID"
assign_role "Storage Blob Data Contributor" "$STORAGE_ID"

github_environment
github_var AZURE_CLIENT_ID "$CLIENT_ID"
github_var AZURE_TENANT_ID "$TENANT_ID"
github_var AZURE_SUBSCRIPTION_ID "$SUBSCRIPTION_ID"
github_var AZURE_LOCATION "$LOCATION"
github_var AKS_VM_SIZE "$VM_SIZE"
github_var TF_STATE_STORAGE_ACCOUNT "$STORAGE"

say "Azure setup is done. Wait about 5 minutes before the first deploy so permissions take effect."
