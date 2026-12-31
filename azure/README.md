# Azure lab

Plans, reviews and applies a small Azure network: `init`, `plan`, AndesOps review, manual
approval, `apply`. The network has no hourly cost; the state storage costs cents.

- Pull requests only validate the configuration. They never get Azure access.
- Start it with **Run workflow** in Actions, on `main`. It shows the plan and
  the AndesOps review in the run summary, then waits for approval in the `azure-apply`
  environment.
- After approval it plans again and applies only if the result is identical to the
  reviewed plan. Saved plans are not reused because they record the identity of the plan job.
- The plan identity is read-only. The apply identity can only manage network resources in
  `rg-andesops-lab`, and only from the approved environment. No password or key is stored.

AndesOps does not approve or block here: a person decides with its review in view.
`andesops.toml` marks the `app` subnet as critical, so its changes need more attention.

`scripts/setup_azure_oidc.sh` creates the connection. Deleting `rg-andesops-lab` removes it,
together with the network and the state; the workflow fails until it is created again.
