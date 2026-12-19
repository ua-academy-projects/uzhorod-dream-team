# -*- coding: utf-8 -*-
# SPDX-License-Identifier: GPL-2.0-or-later
"""Shared helpers of the controller-side plugins: where config.json is and how to read Terraform outputs."""

from __future__ import annotations

import json
import os
import subprocess

from ansible import constants as C


class OsmError(Exception):
    """A readable failure (missing config, terraform not installed, output not available)."""


def config_path(explicit=None):
    """config.json: the explicit path, else $OSM_CONFIG, else ../config.json next to the directory holding ansible.cfg."""
    path = explicit or os.environ.get("OSM_CONFIG")
    if path:
        return os.path.expanduser(path)
    if not C.CONFIG_FILE:
        raise OsmError("ansible.cfg not found: run from the ansible/ directory or set OSM_CONFIG")
    return os.path.normpath(os.path.join(os.path.dirname(C.CONFIG_FILE), "..", "config.json"))


def load_config(explicit=None):
    path = config_path(explicit)
    try:
        with open(path, encoding="utf-8") as fh:
            return json.load(fh)
    except OSError as exc:
        raise OsmError(f"failed to read {path}: {exc}") from exc
    except ValueError as exc:
        raise OsmError(f"{path} is not valid JSON: {exc}") from exc


_outputs = {}


def tf_output(name=None, directory=None):
    """`terraform output -json [name]` in the directory of config.json (the Terraform root), or in `directory` below it.
    Cached for the run.

    The binary is $OSM_TERRAFORM (default: terraform).
    """
    root = os.path.dirname(config_path())
    if directory:
        root = os.path.join(root, directory)
    key = (root, name)
    if key in _outputs:
        return _outputs[key]

    binary = os.environ.get("OSM_TERRAFORM") or "terraform"
    cmd = [binary, f"-chdir={root}", "output", "-no-color", "-json"] + ([name] if name else [])
    try:
        done = subprocess.run(cmd, capture_output=True, text=True, timeout=120, check=False)
    except FileNotFoundError as exc:
        raise OsmError(f"{binary} not found (install Terraform, or point OSM_TERRAFORM at it)") from exc
    except subprocess.TimeoutExpired as exc:
        raise OsmError(f"`{' '.join(cmd)}` timed out") from exc
    if done.returncode != 0:
        # Terraform does not store outputs whose value is null: "not found" is how a null output looks
        if name and "not found" in done.stderr:
            _outputs[key] = None
            return None
        raise OsmError(f"`{' '.join(cmd)}` failed (was `terraform init` / `apply` done in {root}?): {done.stderr.strip()}")
    try:
        value = json.loads(done.stdout)
    except ValueError as exc:
        raise OsmError(f"`{' '.join(cmd)}` did not return JSON: {done.stdout[:200]}") from exc
    _outputs[key] = value
    return value
