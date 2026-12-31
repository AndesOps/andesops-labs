# Azure lab

A complete example of a safe pipeline for Terraform and Azure: plan, review, manual approval and
apply, without stored passwords.

```mermaid
flowchart LR
    A[Run workflow] --> B[Validate]
    B --> C["Plan<br>(read-only identity)"]
    C --> D[AndesOps review]
    D --> E{Approve?}
    E -->|yes| F[Plan again and compare]
    F -->|identical| G["Apply<br>(write identity)"]
    F -->|different| H[Stop]
```

## What it manages

Everything is in the resource group `rg-andesops-lab`.

| Resource | Name | Purpose | Cost |
| --- | --- | --- | --- |
| Virtual network | `vnet-andesops-lab-v2` | `10.20.0.0/16`, without machines or gateways | None |
| Subnet | `snet-app` | `10.20.1.0/24`, marked as critical | None |
| Subnet | `snet-data` | `10.20.2.0/24` | None |
| Network security group | `nsg-app` | Protects `snet-app` | None |
| Security rule | `AllowHttpsFromNetwork` | Port 8443, only from inside the network | None |
| Route table | `rt-app-v2` | Used by `snet-app`, without routes | None |
| Two associations | | Connect `snet-app` with the group and the route table | None |

`setup_azure_oidc.sh` created these, and Terraform does not manage them:

| Resource | Purpose | Cost |
| --- | --- | --- |
| Storage account | Keeps the Terraform state | Cents a month |
| Identity `id-andesops-plan` | Reads Azure to plan | None |
| Identity `id-andesops-apply` | Changes the network after the approval | None |

## What was tested here

1. Create the network from the pipeline.
2. Rename the virtual network, which replaces it with its subnets.
3. Add a security rule and a route table.
4. Rename the route table, delete a route and change the port of the rule.

The [main page](../README.md#what-we-have-seen) compares what Terraform and AndesOps said about
the last three.

[`andesops.toml`](andesops.toml) marks the `app` subnet as critical, so its changes need more
attention. It blocks nothing: a person decides with the review in view.

## Change something

1. Edit `main.tf` in a branch and open a pull request. It only validates the configuration: pull
   requests never get access to Azure.
2. Merge it. Nothing is applied yet.
3. In **Actions → Azure Lab**, choose **Run workflow** on `main`, with the action `apply`.
4. Read the plan and the AndesOps review in the summary of the run.
5. If it is what you expect, choose **Review deployments** and approve `azure-apply`.

## Why it is safe

| Measure | What it avoids |
| --- | --- |
| GitHub signs in to Azure with a temporary identity (OpenID Connect) | Passwords or keys that can be stolen |
| The plan identity can only read | A change before the approval |
| The apply identity can manage only network resources of `rg-andesops-lab`, and only from the approved environment | A mistake that reaches other resources |
| After the approval it plans again and compares | Applying something that nobody reviewed |
| Plans stay in the runner and are never uploaded | Leaking sensitive values |

Saved plans are not reused because they record the identity of the job that created them.

## Delete the network and create it again

The same workflow deletes it, with the same review and approval:

1. In **Actions → Azure Lab**, choose **Run workflow** on `main`, with the action **`destroy`**.
2. Read the summary. Terraform must say `0 to add, 0 to change`, and the AndesOps review is high,
   because everything is deleted, including the critical subnet.
3. Choose **Review deployments** and approve `azure-apply`.

| Deleted | Kept |
| --- | --- |
| Virtual network and its two subnets | Resource group `rg-andesops-lab` |
| Network security group and its rule | Storage of the state |
| Route table | The two identities and the approval in GitHub |
| Associations between them | The code in `main.tf` |

What is kept lets you create the network again: run the workflow with the action `apply`. The
network has no data, so nothing is lost. Another network deleted in this way would lose the
connections of everything inside it.

Deleting the code of `main.tf` would also delete the network, but you would have to restore it
later. Use that only for something that will not come back.

## Create or remove the whole lab

[`scripts/setup_azure_oidc.sh`](../scripts/setup_azure_oidc.sh) creates the resource group, the
storage of the state, the two identities and the approval in GitHub. It shows what it will create
and asks for confirmation. It is written for this repository: to use it in yours, change the names
at the beginning.

Deleting `rg-andesops-lab` removes the network, the state and the identities. The workflow fails
until they are created again.
