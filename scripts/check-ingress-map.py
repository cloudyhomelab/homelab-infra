#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.12"
# dependencies = ["pyyaml==6.0.4"]
# ///
"""Check that every VLAN in global-data/ingress-map.yaml is a VLAN of global-data/ipam.yaml."""

import sys
from pathlib import Path

import yaml

GLOBAL_DATA = Path(__file__).resolve().parent.parent / "global-data"


def load(name: str) -> dict:
    with (GLOBAL_DATA / name).open() as file:
        return yaml.safe_load(file)


def main() -> int:
    ipam = load("ipam.yaml")
    ingress_map = load("ingress-map.yaml")

    vlans = {vlan for group in ipam["vlan_groups"].values() for vlan in group}
    unknown = sorted(set(ingress_map) - vlans)
    if unknown:
        print(f"ingress-map.yaml: not VLANs of ipam.yaml: {', '.join(unknown)}", file=sys.stderr)
        return 1
    print(f"ingress-map.yaml: {len(ingress_map)} VLANs, all in ipam.yaml")
    return 0


if __name__ == "__main__":
    sys.exit(main())
