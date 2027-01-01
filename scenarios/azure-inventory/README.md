# Services shared by two teams

One team shares a network, a storage account, a key vault, a database account, an App Service plan
and an image gallery. Another team uses them from its own Terraform project, and has a web application
without Terraform. Then the first team plans to delete everything.

Its plan says nothing about the other team. AndesOps must find it with an
[inventory of Azure](https://github.com/AndesOps/andesops/blob/main/docs/azure-inventory.md).

| If the first team deletes | Azure shows | How it is known |
| --- | --- | --- |
| The network | A group of machines, a network interface and a peered network | Reference |
| The storage account | The machines that keep their diagnostics there | Address |
| The database account | The machines that read it with their identity | Role |
| The key vault | The web application that reads it with its identity | Role |
| The App Service plan | The web application | Reference |
| The image gallery | An image that the other team keeps inside | Inside |

The other way around, deleting the machines shows the network, the storage account and the database
that they use.

## It is free

The group of machines has 0 instances, the App Service plan is F1, the database is serverless and the
services are empty. There are no disks, public addresses or private endpoints.

## Run it

The identity of the lab can change only networks. Before a run, the owner of the subscription gives it,
only in `rg-andesops-lab` and until the test ends:

- The custom role in [`role.json`](role.json).
- **Role Based Access Control Administrator**, with a condition that allows only the role Reader and
  only for service principals.

In **Actions → Azure Inventory**, choose **Run workflow** on `main` and approve `azure-apply`. It
creates everything, reviews the plans and deletes everything, even if a review fails. The plans of the
review are never applied.

Azure keeps the name of a deleted key vault for 7 days. It is empty and has no cost.
