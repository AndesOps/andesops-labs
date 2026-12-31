"""Print whether a Terraform JSON plan has changes, and a digest of exactly what it would do."""

import hashlib
import json
import sys
from pathlib import Path


def fingerprint(plan):
    if plan.get("errored") or plan.get("complete") is not True:
        raise SystemExit("The plan is incomplete.")
    planned = {key: plan.get(key) for key in ("resource_changes", "output_changes")}
    encoded = json.dumps(planned, sort_keys=True, separators=(",", ":")).encode()
    return bool(plan.get("applyable")), hashlib.sha256(encoded).hexdigest()


if __name__ == "__main__":
    changes, digest = fingerprint(json.loads(Path(sys.argv[1]).read_text(encoding="utf-8")))
    print(f"changes={str(changes).lower()}\nfingerprint={digest}")
