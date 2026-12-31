#!/usr/bin/env bash
# Connect this repository to one Azure resource group without storing passwords or keys.
# Usage: AZURE_CONFIG_DIR=<dir> scripts/setup_azure_oidc.sh <subscription-id> <location>
set -euo pipefail

subscription=${1:?subscription id required}
location=${2:?location required}
: "${AZURE_CONFIG_DIR:?set a dedicated Azure CLI profile to avoid using another account}"
repo=AndesOps/andesops-labs
group=rg-andesops-lab
environment=azure-apply
storage="standesops$(openssl rand -hex 5)"
scope="/subscriptions/$subscription/resourceGroups/$group"
container="$scope/providers/Microsoft.Storage/storageAccounts/$storage/blobServices/default/containers/tfstate"

az account show --subscription "$subscription" \
  --query '{subscription:name, user:user.name, tenant:tenantId}' --output table
echo "Will create in $location: $group, private storage $storage and two identities:"
echo "  plan:  Reader on $group, usable only from main"
echo "  apply: Network Contributor on $group, usable only after approval in GitHub"
read -r -p "Type the resource group name to continue: " answer
[ "$answer" = "$group" ] || { echo "Cancelled."; exit 1; }
[ "$(az group exists --subscription "$subscription" --name "$group")" = false ] \
  || { echo "$group already exists; nothing was changed."; exit 1; }

# New repositories use an immutable subject that contains numeric ids; ask GitHub for it.
prefix=$(gh api "repos/$repo/actions/oidc/customization/sub" --jq .sub_claim_prefix)
[[ "$prefix" == repo:* ]] || { echo "Unexpected OIDC subject prefix."; exit 1; }

# The approval gate must exist before anything in Azure trusts it.
reviewer=$(gh api user --jq .id)
gh api --method PUT "repos/$repo/environments/$environment" --silent --input - <<JSON
{"reviewers":[{"type":"User","id":$reviewer}],
 "deployment_branch_policy":{"protected_branches":false,"custom_branch_policies":true}}
JSON
gh api "repos/$repo/environments/$environment/deployment-branch-policies" \
  --jq '.branch_policies[].name' | grep -qx main \
  || gh api --method POST "repos/$repo/environments/$environment/deployment-branch-policies" \
    --silent -f name=main
[ "$(gh api "repos/$repo/environments/$environment" \
  --jq '[.protection_rules[] | select(.type == "required_reviewers")] | length')" = 1 ] \
  || { echo "The approval gate is missing; stopping."; exit 1; }

for namespace in Microsoft.ManagedIdentity Microsoft.Storage Microsoft.Network; do
  az provider register --subscription "$subscription" --namespace "$namespace" --wait
done
az group create --subscription "$subscription" --name "$group" --location "$location" --output none
az storage account create --subscription "$subscription" --resource-group "$group" --name "$storage" \
  --location "$location" --sku Standard_LRS --kind StorageV2 --min-tls-version TLS1_2 \
  --https-only true --allow-blob-public-access false --allow-shared-key-access false --output none
az storage container-rm create --subscription "$subscription" --resource-group "$group" \
  --storage-account "$storage" --name tfstate --output none

grant() { # principal role scope
  az role assignment create --subscription "$subscription" --assignee-object-id "$1" \
    --assignee-principal-type ServicePrincipal --role "$2" --scope "$3" --output none
}
connect() { # identity subject resource-group-role state-role secret
  az identity create --subscription "$subscription" --resource-group "$group" --name "$1" \
    --location "$location" --output none
  az identity federated-credential create --subscription "$subscription" --resource-group "$group" \
    --identity-name "$1" --name github --audiences api://AzureADTokenExchange \
    --issuer https://token.actions.githubusercontent.com --subject "$2" --output none
  local principal client
  principal=$(az identity show --subscription "$subscription" -g "$group" -n "$1" --query principalId -o tsv)
  client=$(az identity show --subscription "$subscription" -g "$group" -n "$1" --query clientId -o tsv)
  grant "$principal" "$3" "$scope"
  grant "$principal" "$4" "$container"
  printf '%s' "$client" | gh secret set "$5" --repo "$repo"
}
connect id-andesops-plan "$prefix:ref:refs/heads/main" \
  Reader "Storage Blob Data Reader" AZURE_PLAN_CLIENT_ID
connect id-andesops-apply "$prefix:environment:$environment" \
  "Network Contributor" "Storage Blob Data Contributor" AZURE_APPLY_CLIENT_ID

# Identifiers, not credentials. Stored as secrets so that public logs mask them.
az account show --subscription "$subscription" --query tenantId -o tsv | tr -d '\n' \
  | gh secret set AZURE_TENANT_ID --repo "$repo"
printf '%s' "$subscription" | gh secret set AZURE_SUBSCRIPTION_ID --repo "$repo"
printf '%s' "$storage" | gh secret set AZURE_STATE_ACCOUNT --repo "$repo"
echo "Done. To disconnect: az group delete --subscription <id> --name $group"
