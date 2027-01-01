"""Require that AndesOps finds in Azure what the plan of a network does not know.

Usage: check_inventory.py ready AZURE_JSON, or check_inventory.py review REPORT_JSON
"""

import json
import sys
from pathlib import Path

GROUP = "rg-andesops-lab"
WORKER = ("network interface", f"{GROUP}/nic-inventory-worker")
HUB = ("peered network", f"{GROUP}/vnet-inventory-hub")
EXPECTED = {
    "azurerm_virtual_network.app": {WORKER, HUB},
    'azurerm_subnet.app["data"]': {WORKER},
    'azurerm_subnet.app["app"]': set(),
}


def ready(answer: dict) -> bool:
    """Azure needs some time to show new resources, and their connections."""
    rows = {row["id"].lower().rsplit("/", 1)[-1]: row["links"] or [] for row in answer["data"]}
    peers = " ".join(rows.get("vnet-inventory-app", ())).lower()
    return "vnet-inventory-hub" in peers and bool(rows.get("nic-inventory-worker"))


def review(report: dict) -> str:
    if missing := report["azure_inventory"]["missing_networks"]:
        return f"{len(missing)} networks are not in the inventory."
    found = {item["address"]: {(user["kind"], user["name"].lower())
                               for user in item.get("used_in_azure_by", [])}
             for item in report["risk_assessment"]["changes"]}
    return "" if found == EXPECTED else f"Expected {EXPECTED}\nFound {found}"


def main() -> None:
    mode, path = sys.argv[1:]
    content = json.loads(Path(path).read_text(encoding="utf-8"))
    if mode == "ready":
        raise SystemExit(0 if ready(content) else 1)
    if problem := review(content):
        raise SystemExit(problem)
    print("PASS: AndesOps found the network interface and the peered network of the other team.")


if __name__ == "__main__":
    main()
