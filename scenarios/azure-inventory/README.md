# A network shared by two teams

One team has a network. Another team connects its own network and a network interface to it, from
another Terraform project. Then the first team plans to delete its network.

The plan of the first team says nothing about the other one. AndesOps must find it with an
[inventory of Azure](https://github.com/AndesOps/andesops/blob/main/docs/azure-inventory.md).

| Folder | Who | What |
| --- | --- | --- |
| `network/` | The team that deletes | `vnet-inventory-app` with two subnets |
| `other-team/` | The team that would be affected | `vnet-inventory-hub`, its peering and `nic-inventory-worker` |

## Run it

In **Actions → Azure Inventory**, choose **Run workflow** on `main` and approve `azure-apply`. It
creates everything in `rg-andesops-lab`, reviews the plan and deletes everything, even if the review
fails. The plan is never applied. These resources have no hourly cost.
