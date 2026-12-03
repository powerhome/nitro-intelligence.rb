"""Exercise the production resolver entry point on the public runner."""
import json
from pathlib import Path
import subprocess
import tempfile
import unittest

from public_fixture import CANDIDATES, write_snapshot

COMPAT_DIR = Path(__file__).resolve().parents[1]


class ResolverContainerTest(unittest.TestCase):
    def test_check_returns_the_verdict_for_each_candidate(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            snapshot = root / "snapshot"
            ruby = (COMPAT_DIR / ".ruby-version").read_text().strip()
            # This snapshot selects Bundler 4 through its BUNDLED WITH entry.
            write_snapshot(snapshot, ruby, "4.0.22")
            # The production workflow fetches the snapshot with umask 077.
            for path in snapshot.iterdir():
                path.chmod(0o600)

            candidate = root / "candidate.json"
            for requirement, expected_status in CANDIDATES:
                with self.subTest(requirement=requirement):
                    candidate.write_text(json.dumps({
                        "version": "2.0.0",
                        "ruby": [">= 3.3"],
                        "dependencies": {"rspec-support": [requirement]},
                    }))
                    run = subprocess.run(["bash", COMPAT_DIR / "resolve/check.sh", snapshot, candidate],
                                         capture_output=True, text=True)
                    self.assertEqual(run.returncode, expected_status, run.stdout + run.stderr)
                    if expected_status == 6:
                        self.assertIn("rspec-support", run.stderr)


if __name__ == "__main__":
    unittest.main()
