"""Policy reference for an independently hosted pull request gate."""

from collections.abc import Iterable, Mapping
from pathlib import PurePosixPath
from typing import Any


ALWAYS_REQUIRED = (
    (".github/workflows/quality.yml", "terraform"),
    (".github/workflows/quality.yml", "secrets"),
    (".github/workflows/security.yml", "zizmor"),
)
ROOT_CHECKS = {
    "dns": (".github/workflows/terraform-dns.yml", ("checkov", "terraform")),
    "kms": (".github/workflows/terraform-kms.yml", ("checkov", "terraform")),
}


def _changed_paths(files: Iterable[str | Mapping[str, Any]]) -> set[str]:
    paths: set[str] = set()
    for changed_file in files:
        if isinstance(changed_file, str):
            paths.add(changed_file)
            continue
        for key in ("filename", "previous_filename", "path"):
            path = changed_file.get(key)
            if isinstance(path, str):
                paths.add(path)
    return paths


def evaluate(
    changed_files: Iterable[str | Mapping[str, Any]],
    checks: Iterable[Mapping[str, Any]],
    *,
    head_sha: str,
    trusted_source: str,
    is_fork: bool = False,
    workflow_reviewed: bool = False,
) -> dict[str, Any]:
    """Evaluate trusted check evidence; callers must independently establish its provenance."""
    paths = _changed_paths(changed_files)
    workflow_changed = any(path.startswith(".github/workflows/") for path in paths)
    required = list(ALWAYS_REQUIRED)
    applicable_roots: list[str] = []

    for root, (workflow, jobs) in ROOT_CHECKS.items():
        root_changed = any(
            path.startswith(f"{root}/") and PurePosixPath(path).name != "README.md"
            for path in paths
        )
        if root_changed or workflow in paths:
            applicable_roots.append(root)
            required.extend((workflow, job) for job in jobs)

    observed = list(checks)
    results = []
    issues = []
    for workflow, job in required:
        matches = [
            check
            for check in observed
            if check.get("workflow") == workflow
            and check.get("job") == job
            and check.get("head_sha") == head_sha
            and check.get("source") == trusted_source
            and check.get("definition_trusted") is True
        ]
        if not matches:
            state = "missing"
        elif len(matches) != 1:
            state = "ambiguous"
        elif matches[0].get("status") != "completed" or matches[0].get("conclusion") != "success":
            state = matches[0].get("conclusion") or matches[0].get("status") or "unknown"
        else:
            state = "success"
        results.append({"workflow": workflow, "job": job, "state": state})
        if state != "success":
            issues.append(f"{workflow}:{job} is {state}")

    if workflow_changed and not workflow_reviewed:
        issues.append("workflow changes require independent code-owner review")
    if is_fork and applicable_roots:
        roots = ", ".join(applicable_roots)
        issues.append(
            f"fork changes to {roots} require reviewed same-repository plan execution"
        )

    return {
        "passed": not issues,
        "required": results,
        "workflow_changed": workflow_changed,
        "applicable_roots": applicable_roots,
        "issues": issues,
    }
