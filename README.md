# AndesOps Labs

Real Terraform plan scenarios for validating the AndesOps infrastructure intelligence engine.
These labs use **only** the built-in `terraform_data` resource and local state.
They do not need a cloud account, deploy Azure resources, or contact a cloud provider.
GitHub-hosted runner usage is subject to the organization's Actions allowance.

## Scenarios

| Lab | Expected Terraform operations | AndesOps coverage |
| --- | --- | --- |
| Lifecycle | create, update, replacement, delete, no-op | Implicit and explicit edges, direct/transitive potential impact, destructive gate |
| Indexed/module | count, for_each, child module | Classifies changes; currently reports indexed/module instances as unmapped |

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

With a trusted checkout of the private `AndesOps/andesops` repository:

```sh
python -m venv .venv
source .venv/bin/activate
python -m pip install ../andesops
python scripts/run_labs.py --with-andesops
```

The complete integration checks Terraform versus AndesOps operation counts, graph
evidence, direction and distance of impact, destructive policy exit codes, and
explicit reporting of unsupported graph coverage. A failed assertion fails the run.

## GitHub Actions

Pull requests and pushes to main run the Terraform-only checks automatically.
The separate integration job runs only when manually dispatched on main. It installs
the AndesOps wheel published in the release pinned by `ANDESOPS_RELEASE` in the workflow,
after verifying it against the release checksums. It does not check out the core source.

The core releases are private, so the default token cannot download them. Configure
`ANDESOPS_CORE_READ_TOKEN` as an Actions secret with fine-grained, read-only Contents
access specifically to `AndesOps/andesops`; never paste its value into logs, code, PRs
or chat. GitHub has no release-only permission, so this token can also read the source.
The token is exposed only to the credential check and download steps, not to Terraform
or the labs. Terraform-only success does **not** mean core integration has passed.

The lab validates plan semantics and observed configuration evidence, not live
Azure behaviors or actual incident prediction. Provider-specific testing is deferred.
