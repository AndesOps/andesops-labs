#!/usr/bin/env bash
# A web application of a team that does not use Terraform, in the free plan of the first team.
# It reads the key vault with its own identity. Usage: web_app.sh create|delete
set -euo pipefail

site="$GROUP/providers/Microsoft.Web/sites/app-inventory-$TF_VAR_suffix?api-version=2023-12-01"
vault="$GROUP/providers/Microsoft.KeyVault/vaults/kvinv$TF_VAR_suffix"
role_name=$(python3 -c "import sys, uuid; print(uuid.uuid5(uuid.NAMESPACE_URL, sys.argv[1]))" "$vault")
role="$vault/providers/Microsoft.Authorization/roleAssignments/$role_name?api-version=2022-04-01"
group=${GROUP#https://management.azure.com}
subscription=${group%/resourceGroups/*}

if [ "$1" = delete ]; then
  # Azure answers without an error when they do not exist, but not if the vault is missing.
  az rest --method delete --url "$role" --output none || echo "The role was not there."
  az rest --method delete --url "$site" --output none || echo "The application was not there."
  exit
fi

principal=$(az rest --method put --url "$site" --query identity.principalId --output tsv --body "{
  \"location\": \"mexicocentral\", \"kind\": \"app,linux\",
  \"tags\": {\"purpose\": \"inventory-test\"}, \"identity\": {\"type\": \"SystemAssigned\"},
  \"properties\": {\"serverFarmId\": \"$group/providers/Microsoft.Web/serverfarms/plan-inventory\", \"httpsOnly\": true}}")
# Reader, which does not see the secrets.
az rest --method put --url "$role" --output none --body "{\"properties\": {
  \"roleDefinitionId\": \"$subscription/providers/Microsoft.Authorization/roleDefinitions/acdd72a7-3385-48ef-bd42-f606fba81ae7\",
  \"principalId\": \"$principal\", \"principalType\": \"ServicePrincipal\"}}"
echo "The web application was created."
