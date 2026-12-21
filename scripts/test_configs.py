#!/usr/bin/env python3
"""Write test variants of config.example.json for infra/tests (one per cluster engine and cloud)."""

from __future__ import annotations

import copy
import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def main() -> None:
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "infra/tests/generated"
    out.mkdir(parents=True, exist_ok=True)
    example = json.loads((ROOT / "config.example.json").read_text(encoding="utf-8"))
    (out / "k3s.json").write_text(json.dumps(example, indent=1), encoding="utf-8")
    for cloud in ("gcp", "azure", "aws"):
        config = copy.deepcopy(example)
        config["kubernetes"].update(engine="managed", cloud=cloud)
        if cloud == "aws":  # EKS needs two availability zones.
            config["clouds"]["aws"]["network"]["private_subnets"]["private-b"] = {"cidr": "10.20.2.0/24", "zone": "eu-north-1b"}
        (out / f"managed-{cloud}.json").write_text(json.dumps(config, indent=1), encoding="utf-8")
    key = out / "operator_key"
    if not key.exists():
        subprocess.run(["ssh-keygen", "-q", "-t", "rsa", "-b", "2048", "-N", "", "-C", "terraform-test", "-f", str(key)], check=True)
    print(f"Test configurations written to {out}")


if __name__ == "__main__":
    main()
