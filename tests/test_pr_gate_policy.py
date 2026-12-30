import json
import unittest
from pathlib import Path

from scripts.pr_gate_policy import ALWAYS_REQUIRED, ROOT_CHECKS, evaluate


HEAD_SHA = "abc123"
TRUSTED_SOURCE = "trusted-gate-app"


def successful_checks(roots=()):
    jobs = list(ALWAYS_REQUIRED)
    for root in roots:
        workflow, root_jobs = ROOT_CHECKS[root]
        jobs.extend((workflow, job) for job in root_jobs)
    return [
        {
            "workflow": workflow,
            "job": job,
            "head_sha": HEAD_SHA,
            "source": TRUSTED_SOURCE,
            "definition_trusted": True,
            "status": "completed",
            "conclusion": "success",
        }
        for workflow, job in jobs
    ]


class PullRequestGatePolicyTests(unittest.TestCase):
    def test_path_fixtures(self):
        fixture_path = Path(__file__).parent / "fixtures/pr_gate_cases.json"
        cases = json.loads(fixture_path.read_text())
        for case in cases:
            with self.subTest(case=case["name"]):
                report = evaluate(
                    case["changed_files"],
                    successful_checks(case["applicable_roots"]),
                    head_sha=HEAD_SHA,
                    trusted_source=TRUSTED_SOURCE,
                    is_fork=case["is_fork"],
                    workflow_reviewed=case["workflow_reviewed"],
                )
                self.assertEqual(report["applicable_roots"], case["applicable_roots"])
                self.assertEqual(report["workflow_changed"], case["workflow_changed"])
                if case["expected_issue"] is None:
                    self.assertTrue(report["passed"], report["issues"])
                else:
                    self.assertIn(case["expected_issue"], report["issues"])
                    self.assertFalse(report["passed"])

    def test_same_named_jobs_are_scoped_to_workflow(self):
        checks = successful_checks(("dns",))
        checks = [check for check in checks if check["job"] != "terraform"]
        report = evaluate(
            ["dns/records.tf"],
            checks,
            head_sha=HEAD_SHA,
            trusted_source=TRUSTED_SOURCE,
        )
        dns_terraform = next(
            result
            for result in report["required"]
            if result["workflow"] == ROOT_CHECKS["dns"][0] and result["job"] == "terraform"
        )
        self.assertEqual(dns_terraform["state"], "missing")

    def test_missing_failed_pending_cancelled_and_skipped_checks_fail(self):
        for status, conclusion in (
            ("missing", None),
            ("completed", "failure"),
            ("in_progress", None),
            ("completed", "cancelled"),
            ("completed", "skipped"),
        ):
            with self.subTest(status=status, conclusion=conclusion):
                checks = successful_checks()
                if status == "missing":
                    checks = checks[1:]
                else:
                    checks[0]["status"] = status
                    checks[0]["conclusion"] = conclusion
                report = evaluate(
                    ["README.md"],
                    checks,
                    head_sha=HEAD_SHA,
                    trusted_source=TRUSTED_SOURCE,
                )
                self.assertFalse(report["passed"])

    def test_wrong_sha_source_or_definition_is_not_evidence(self):
        for field, value in (
            ("head_sha", "old-sha"),
            ("source", "pull-request-workflow"),
            ("definition_trusted", False),
        ):
            with self.subTest(field=field):
                checks = successful_checks()
                checks[0][field] = value
                report = evaluate(
                    ["README.md"],
                    checks,
                    head_sha=HEAD_SHA,
                    trusted_source=TRUSTED_SOURCE,
                )
                self.assertFalse(report["passed"])
                self.assertEqual(report["required"][0]["state"], "missing")

    def test_duplicate_matching_evidence_is_ambiguous(self):
        checks = successful_checks()
        checks.append(checks[0].copy())
        report = evaluate(
            ["README.md"],
            checks,
            head_sha=HEAD_SHA,
            trusted_source=TRUSTED_SOURCE,
        )
        self.assertEqual(report["required"][0]["state"], "ambiguous")
        self.assertFalse(report["passed"])

    def test_workflow_change_requires_independent_review(self):
        report = evaluate(
            [".github/workflows/terraform-kms.yml"],
            successful_checks(("kms",)),
            head_sha=HEAD_SHA,
            trusted_source=TRUSTED_SOURCE,
            workflow_reviewed=True,
        )
        self.assertTrue(report["passed"], report["issues"])
        self.assertTrue(report["workflow_changed"])


if __name__ == "__main__":
    unittest.main()
