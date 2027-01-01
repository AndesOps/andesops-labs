"""Require that AndesOps finds in Azure what the plans of the two teams do not know.

Usage: check_inventory.py platform|machines REPORT_JSON SUFFIX
"""

import json
import sys
from pathlib import Path

GROUP = "rg-andesops-lab"


def expected(mode: str, suffix: str) -> dict:
    """For each deleted resource: who uses it, and what is inside it, with the evidence."""
    machines = ("virtual machine scale set", f"{GROUP}/vmss-inventory")
    worker = ("network interface", f"{GROUP}/nic-inventory-worker", "reference")
    hub = ("virtual network", f"{GROUP}/vnet-inventory-hub", "reference")
    web = ("web app", f"{GROUP}/app-inventory-{suffix}")
    identity = ("managed identity", f"{GROUP}/id-inventory-machines", "role")
    if mode == "machines":
        return {"azurerm_linux_virtual_machine_scale_set.machines": {"uses": {
            ("virtual network", f"{GROUP}/vnet-inventory-app", "reference"),
            ("storage account", f"{GROUP}/stinv{suffix}", "address"),
            ("Cosmos DB account", f"{GROUP}/cosmos-inv-{suffix}", "role")}}}
    return {
        "azurerm_virtual_network.app": {
            "used_by": {worker, hub, (*machines, "reference")}},
        'azurerm_subnet.app["data"]': {"used_by": {worker}},
        'azurerm_subnet.app["app"]': {"used_by": {(*machines, "reference")}},
        "azurerm_storage_account.logs": {"used_by": {(*machines, "address")}},
        "azurerm_cosmosdb_account.orders": {"used_by": {(*machines, "role"), identity}},
        "azurerm_key_vault.secrets": {"used_by": {(*web, "role")}},
        "azurerm_service_plan.web": {"used_by": {(*web, "reference")}},
        "azurerm_shared_image_gallery.images": {"contains": {
            ("image definition", f"{GROUP}/gal_inventory/base", "inside")}},
    }


def problems(mode: str, suffix: str, report: dict) -> list[str]:
    if missing := report["azure_inventory"]["missing_resources"]:
        return [f"{len(missing)} resources are not in the inventory yet."]
    changes = {item["address"]: item.get("azure", {})
               for item in report["risk_assessment"]["changes"]}
    result = []
    for address, groups in expected(mode, suffix).items():
        for group in ("uses",) if mode == "machines" else ("used_by", "contains"):
            found = {(one["kind"], one["name"].lower(), one["evidence"])
                     for one in changes.get(address, {}).get(group, {}).get("resources", [])}
            if found != groups.get(group, set()):
                result.append(f"{address} {group}: expected {sorted(groups.get(group, ()))}, "
                              f"found {sorted(found)}")
    if mode == "platform" and changes.keys() != expected(mode, suffix).keys():
        result.append(f"The plan deletes {sorted(changes)}")
    return result


def main() -> None:
    mode, path, suffix = sys.argv[1:]
    if found := problems(mode, suffix, json.loads(Path(path).read_text(encoding="utf-8"))):
        raise SystemExit("\n".join(found))
    print(f"PASS: {mode}, every connection was found and nothing else.")


if __name__ == "__main__":
    main()
