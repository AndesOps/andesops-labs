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

A virtual network with two subnets, a network security group with one rule, a route table and their
associations. None of them has an hourly cost; the storage of the state costs cents.

[`andesops.toml`](andesops.toml) marks the `app` subnet as critical, so its changes need more
attention. It blocks nothing: a person decides with the review in view.

## Change something

1. Edit `main.tf` in a branch and open a pull request. It only validates the configuration: pull
   requests never get access to Azure.
2. Merge it. Nothing is applied yet.
3. In **Actions → Azure Lab**, choose **Run workflow** on `main`.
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

## Create or remove it

[`scripts/setup_azure_oidc.sh`](../scripts/setup_azure_oidc.sh) creates the resource group, the
storage of the state, the two identities and the approval in GitHub. It shows what it will create
and asks for confirmation. It is written for this repository: to use it in yours, change the names
at the beginning.

Deleting `rg-andesops-lab` removes the network, the state and the identities. The workflow fails
until they are created again.
