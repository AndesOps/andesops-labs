# AndesOps Labs

Real Terraform plan scenarios for validating the AndesOps infrastructure intelligence engine.
These labs use **only** the built-in `terraform_data` resource and local state.
They do not need a cloud account, deploy Azure resources, or contact a cloud provider.
GitHub-hosted runner usage is subject to the organization's Actions allowance.

## Scenarios

| Lab | Expected Terraform operations | AndesOps coverage |
| --- | --- | --- |
| Lifecycle | create, update, replacement, delete, no-op | Implicit and explicit edges, direct/transitive potential impact, destructive gate |
| Indexed/module | count, for_each, child module | Maps every instance; a root change reaches all of them and the child module |

Use Terraform 1.10.5 (CI pin) and Python 3.12+. From the repository root:

```sh
terraform fmt -check -recursive scenarios
python scripts/run_labs.py
```

The runner copies each scenario to a disposable temporary directory, generates a saved plan
and checks its JSON. It applies **only** the verified local `terraform_data` baseline
in the lifecycle scenario so a subsequent plan can exercise updates, replacements and
deletion. It never applies the changed plan. No cloud credentials or inherited Terraform
CLI overrides are passed to subprocesses. Do not add cloud providers to these scenarios.
State, plans and reports are not committed or uploaded.

## Run against AndesOps locally

With a checkout of [AndesOps/andesops](https://github.com/AndesOps/andesops) next to this one:

```sh
python -m venv .venv
source .venv/bin/activate
python -m pip install ../andesops
python scripts/run_labs.py --with-andesops
```

The complete integration checks Terraform versus AndesOps operation counts, graph
evidence, direction and distance of impact, destructive policy exit codes, and
complete mapping of indexed and module instances. A failed assertion fails the run.

## GitHub Actions

Pull requests and pushes to main first run the Terraform-only checks, then the
integration job. It downloads the AndesOps wheel from the public release pinned by
`ANDESOPS_RELEASE`, verifies its SHA-256 checksum, installs it and runs every scenario
against it. No token or secret is needed. Terraform-only success does **not** mean the
integration has passed.

The lab validates plan semantics and observed configuration evidence, not live
Azure behaviors or actual incident prediction. Provider-specific testing is deferred.
