"""Generate genuine Terraform plans in disposable local-only workspaces."""

import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
PREFIX = "terraform_data."
CORE_OPERATIONS = {
    ("create",): "create",
    ("no-op",): "no-op",
    ("update",): "update",
    ("delete",): "delete",
    ("delete", "create"): "replace-delete-first",
    ("create", "delete"): "replace-create-first",
}


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def run(args, cwd, expected=0):
    # Do not inherit TF_CLI_ARGS, cloud credentials or remote Terraform settings.
    env = {key: os.environ[key] for key in ("PATH", "HOME", "SYSTEMROOT", "TMPDIR")
           if key in os.environ}
    env.update(TF_IN_AUTOMATION="1", TF_CLI_CONFIG_FILE=str(cwd / "local.tfrc"))
    (cwd / "local.tfrc").write_text("disable_checkpoint = true\n", encoding="utf-8")
    result = subprocess.run(args, cwd=cwd, env=env, text=True,
                            capture_output=True, timeout=120, check=False)
    require(result.returncode == expected,
            f"{args[0]} {args[1]} exited {result.returncode}, expected {expected}: "
            f"{result.stderr[-3000:]}")
    return result.stdout


def plan(cwd, name, extra=()):
    binary = cwd / f"{name}.tfplan"
    run(["terraform", "plan", "-input=false", "-no-color", f"-out={binary}", *extra], cwd)
    raw = run(["terraform", "show", "-json", str(binary)], cwd)
    path = cwd / f"{name}.plan.json"
    path.write_text(raw, encoding="utf-8")
    parsed = json.loads(raw)
    require(parsed.get("complete") is True and parsed.get("errored") is False,
            f"{name}: incomplete or errored Terraform plan")
    require(all(c["provider_name"] == "terraform.io/builtin/terraform"
                and c["type"] == "terraform_data" and c["mode"] == "managed"
                for c in parsed["resource_changes"]), f"{name}: non-local resource")
    return path, parsed, binary


def operations(raw):
    return {entry["address"]: tuple(entry["change"]["actions"])
            for entry in raw["resource_changes"]}


def core_report(cwd, path, raw, gate):
    command = [sys.executable, "-m", "andesops", "scan", "--plan", str(path),
               "--impact", "--include-addresses"]
    report = json.loads(run(command, cwd))
    require(report["analysis_status"] == "complete_within_scope", "Core analysis incomplete")
    expected = {}
    for action in operations(raw).values():
        key = CORE_OPERATIONS[action]
        expected[key] = expected.get(key, 0) + 1
    require(report["operation_counts"] == expected, "Core classification differs from Terraform")
    gated = json.loads(run(command + ["--fail-on-destructive"], cwd, expected=gate))
    require(gated["decision"] == ("blocked_by_policy" if gate else "policy_passed"),
            "Incorrect destructive gate decision")
    return report


def assert_impact(report):
    graph = report["dependency_graph"]
    nodes = {node["resource_index"]: node["address"] for node in graph["nodes"]}
    edges = {(nodes[e["dependent_index"]], nodes[e["dependency_index"]]): e["evidence"]
             for e in graph["edges"]}
    require("configuration_reference" in edges.get((PREFIX + "subnet", PREFIX + "network"), []),
            "Missing implicit dependency evidence")
    require("explicit_depends_on" in edges.get((PREFIX + "application", PREFIX + "subnet"), []),
            "Missing explicit dependency evidence")
    impact = report["impact_analysis"]
    require(impact["cycle_observed"] is False and not impact["budget_exhausted"],
            "Unexpected cycle or exhausted budget")
    seed = next(s for s in impact["seeds"] if s["address"] == PREFIX + "network")
    targets = {item["address"]: item["distance"] for item in seed["potentially_affected"]}
    require(targets == {PREFIX + "subnet": 1, PREFIX + "application": 2},
            f"Unexpected network impact: {targets}")


def assert_indexed_impact(report, dependents):
    require(report["dependency_graph"]["unmapped_resource_count"] == 0,
            "Indexed or module resources are not mapped")
    seeds = {seed["address"]: {item["address"]: item["distance"]
                               for item in seed["potentially_affected"]}
             for seed in report["impact_analysis"]["seeds"]}
    require(seeds.pop(PREFIX + "root") == dict.fromkeys(dependents, 1),
            "Root change does not reach every instance and the child module")
    require(not any(seeds.values()), "Unexpected impact between independent instances")


def lifecycle(cwd, with_core):
    run(["terraform", "init", "-input=false", "-no-color"], cwd)
    run(["terraform", "validate", "-no-color"], cwd)
    path, raw, baseline = plan(cwd, "create")
    require(operations(raw) == {PREFIX + name: ("create",) for name in
                               ("network", "subnet", "application", "independent", "obsolete")},
            "Unexpected baseline actions")
    if with_core:
        assert_impact(core_report(cwd, path, raw, 0))
    # Apply ONLY the verified built-in terraform_data baseline in a temporary local state.
    run(["terraform", "apply", "-input=false", "-no-color", str(baseline)], cwd)
    (cwd / "obsolete.tf").unlink()
    path, raw, _ = plan(cwd, "change", ("-var=generation=2",))
    require(operations(raw) == {
        PREFIX + "network": ("update",),
        PREFIX + "subnet": ("delete", "create"),
        PREFIX + "application": ("no-op",),
        PREFIX + "independent": ("no-op",),
        PREFIX + "obsolete": ("delete",),
    }, "Unexpected lifecycle changes")
    if with_core:
        report = core_report(cwd, path, raw, 2)
        assert_impact(report)
        seed = next(s for s in report["impact_analysis"]["seeds"]
                    if s["address"] == PREFIX + "obsolete")
        # The prior state in the plan shows that nothing depended on the removed resource.
        require(seed["status"] == "partial" and seed["potentially_affected"] == [],
                "Removed resource was not resolved from the prior state")
    print("PASS lifecycle: create, update, replace, delete, no-op")


def indexed(cwd, with_core):
    run(["terraform", "init", "-input=false", "-no-color"], cwd)
    run(["terraform", "validate", "-no-color"], cwd)
    path, raw, _ = plan(cwd, "indexed")
    expected = {PREFIX + "root", PREFIX + "counted[0]", PREFIX + "counted[1]",
                PREFIX + 'keyed["east"]', PREFIX + 'keyed["west"]',
                "module.child.terraform_data.child"}
    require(operations(raw) == dict.fromkeys(expected, ("create",)),
            "Unexpected indexed/module instances")
    if with_core:
        report = core_report(cwd, path, raw, 0)
        assert_indexed_impact(report, expected - {PREFIX + "root"})
    print("PASS indexed: count, for_each, child module")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--with-andesops", action="store_true",
                        help="Also require the installed AndesOps core and validate its report")
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="andesops-labs-") as temporary:
        base = Path(temporary)
        for name, scenario in (("lifecycle", lifecycle), ("indexed", indexed)):
            destination = base / name
            shutil.copytree(ROOT / "scenarios" / name, destination)
            scenario(destination, args.with_andesops)
    print("PASS all labs" if args.with_andesops else
          "PASS Terraform scenarios only; AndesOps integration was not requested")


if __name__ == "__main__":
    main()
