<p align="center">
  <img src="assets/banner.svg" alt="AndesOps Labs: real Terraform changes, reviewed and applied" width="100%">
</p>

<p align="center">
  <a href="https://github.com/AndesOps/andesops-labs/actions/workflows/labs.yml"><img src="https://github.com/AndesOps/andesops-labs/actions/workflows/labs.yml/badge.svg?branch=main" alt="Terraform Labs status"></a>
  <img src="https://img.shields.io/badge/terraform-1.10.5-134152" alt="Terraform 1.10.5">
  <img src="https://img.shields.io/badge/andesops-v0.1.0--alpha.10-f28c38" alt="AndesOps v0.1.0-alpha.10">
</p>

<p align="center">
  <a href="#the-labs">The labs</a> ·
  <a href="#what-we-have-seen">Results</a> ·
  <a href="#run-the-local-scenarios">Run them</a> ·
  <a href="azure/README.md">Azure lab</a>
</p>

# AndesOps Labs

This is where [AndesOps](https://github.com/AndesOps/andesops) meets real Terraform plans. The labs
check that what it says matches what Terraform does, and work as examples to copy.

## The labs

| Lab | What it shows | Needs a cloud account |
| --- | --- | --- |
| [Local scenarios](#run-the-local-scenarios) | Plans that Terraform generates with local resources, compared with the review | No |
| [Shared services](scenarios/azure-inventory) | Two teams share a network, a database, storage and more, and AndesOps finds in Azure what the plan of one does not know about the other | Yes |
| [Azure network](azure/README.md) | A complete pipeline: plan, review, manual approval and apply | Yes |
| [Pull request comment](samples/README.md) | The [action](https://github.com/AndesOps/andesops-action) that comments a review | No |

```mermaid
flowchart LR
    A[terraform plan] --> B[AndesOps review]
    B --> C{A person approves?}
    C -->|yes| D[terraform apply]
    C -->|no| E[Nothing changes]
```

## What we have seen

Three changes of the real Azure network, reviewed before they were applied:

| Change | Terraform said | AndesOps said |
| --- | --- | --- |
| Rename the virtual network | 4 to add, 4 to destroy | 🔴 High: three resources depend on it |
| Add a firewall rule and a route table | 4 to add | 🟠 Medium: they affect a network in use |
| Rename the route table and delete a route | 2 to add, 1 to change, 3 to destroy | 🔴 High: the critical subnet depends on it |

You can see [a review written in a pull request](https://github.com/AndesOps/andesops-labs/pull/9).

## Run the local scenarios

They use only the `terraform_data` resource, which is part of Terraform, and local state. They do
not contact any cloud. You need Terraform 1.10.5 and Python 3.12 or later:

```bash
terraform fmt -check -recursive scenarios
python scripts/run_labs.py
```

| Scenario | Operations | What it checks |
| --- | --- | --- |
| `lifecycle` | Create, update, replace, delete and no change | Direct and indirect dependents, and the gate that blocks deletions |
| `indexed` | `count`, `for_each` and a child module | Every instance is found, and a change of the root reaches all of them |

To compare them with AndesOps, clone [its repository](https://github.com/AndesOps/andesops) next to
this one:

```bash
python -m venv .venv
source .venv/bin/activate
python -m pip install ../andesops
python scripts/run_labs.py --with-andesops
```

The script works in a temporary folder. It applies only the first version of the `lifecycle`
scenario, which is local, so that a second plan has something to change. It never applies that
second plan. Plans and state are never committed or uploaded.

## Workflows

| Workflow | When | What it does |
| --- | --- | --- |
| **Terraform Labs** | Every pull request and push to `main` | Runs the scenarios, alone and with the published AndesOps package, after checking its SHA-256 |
| **Azure Inventory** | By hand, with approval | Creates free services of two teams, reviews the plans that delete them, and deletes everything |
| **Azure Lab** | By hand, on `main` | Plans, reviews, waits for approval and applies |
| **Pull Request Review** | When the sample changes | Writes the review as a comment |

None of them stores a password or a personal token.

## What the labs do not prove

They compare the review with the plan, and a small network with its result in Azure. They do not
measure real interruptions, and they cover few services. Do not add real plans here: use synthetic
or sanitized ones.

## License

[Apache License 2.0](LICENSE). You can use, change and share it, also in a company. If you
share it, include the license, keep the notices and say which files you changed. It comes without
warranty.
