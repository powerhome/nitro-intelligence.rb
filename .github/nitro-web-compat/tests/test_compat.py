"""End-to-end tests with a synthetic consumer, two Git commits and public RubyGems metadata."""
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

from public_fixture import CANDIDATES, write_snapshot

COMPAT_DIR = Path(__file__).resolve().parents[1]
CANDIDATE_DIR = COMPAT_DIR / "candidate"
sys.path.insert(0, str(CANDIDATE_DIR))

import candidate

GEMSPEC = '''require_relative "lib/nitro_intelligence/version"
require_relative "dependencies"

Gem::Specification.new do |s|
  s.name = "nitro_intelligence"
  s.version = NitroIntelligence::VERSION
  s.required_ruby_version = '>= 3.3'
  REQUIREMENTS.each { |name, bounds| s.add_dependency(name, *bounds) }
  s.add_development_dependency 'test-only'
end
'''
VERSION = 'module NitroIntelligence\n  VERSION = "2.0.0".freeze\nend\n'


def resolve(work, snapshot, bundler, metadata):
    (work / "candidate.json").write_bytes(metadata)
    return subprocess.run(["ruby", COMPAT_DIR / "resolve" / "resolve.rb", snapshot, "candidate.json"],
                          cwd=work, capture_output=True, text=True,
                          env={**os.environ, "BUNDLER_VERSION": bundler, "BUNDLE_IGNORE_CONFIG": "1"})


class CompatibilityTest(unittest.TestCase):
    def test_invalid_loader_output_is_rejected(self):
        valid = {"name": "nitro_intelligence", "platform": "ruby", "version": "2.0.0",
                 "ruby": [">= 3.3"], "dependencies": {}}
        for change in [
            {"name": "other"}, {"platform": "java"}, {"version": []}, {"ruby": []},
            {"ruby": ">= 3.3"}, {"ruby": [">= 3.3\n"]}, {"unknown": True},
            {"dependencies": {"a/b": ["= 1"]}}, {"dependencies": {"a": [1]}},
            {"dependencies": {f"gem-{n}": [">= 0"] for n in range(129)}},
        ]:
            with self.subTest(change=change), self.assertRaises(ValueError):
                candidate.metadata(io.BytesIO(json.dumps({**valid, **change}).encode()))
        encoded = json.dumps(valid).encode()
        for raw in [b"", encoded + b"junk", encoded.replace(b'"ruby": [', b'"ruby": [], "ruby": ['),
                    encoded + b" " * candidate.MAX_BYTES]:
            with self.subTest(size=len(raw)), self.assertRaises(ValueError):
                candidate.metadata(io.BytesIO(raw))

    def test_incompatible_ruby_requirement_exits_with_solve_failure(self):
        with tempfile.TemporaryDirectory() as tmp:
            work = Path(tmp)
            snapshot = work / "snapshot"
            ruby, bundler = subprocess.check_output(
                ["ruby", "-rbundler", "-e", "puts RUBY_VERSION, Bundler::VERSION"], text=True).splitlines()
            write_snapshot(snapshot, ruby, bundler)
            metadata = json.dumps({"version": "1", "ruby": [">= 99"],
                                   "dependencies": {"rspec-support": ["~> 3.12.0"]}}).encode()
            run = resolve(work, snapshot, bundler, metadata)
            self.assertEqual(run.returncode, 6, run.stdout + run.stderr)

    def test_candidate_version_requirements_in_components_and_gemfile(self):
        bundler = subprocess.check_output(["ruby", "-rbundler", "-e", "print Bundler::VERSION"], text=True)
        # Bundler can report an excluded version as SolveFailure (6) or GemNotFound (7).
        for component, gemfile, version, expected_codes in [
            (">= 2.2, < 5.0", "= 4.4.0", "5.0.0", (0,)),
            ("= 4.4.0", ">= 2.2, < 5.0", "5.0.0", (0,)),
            ("~> 4.4", "<= 4.4.0", "5.0.0", (0,)),
            (">= 4.0, < 5.0", ">= 2.2, < 5.0", "4.5.0", (0,)),
            (">= 2.2, < 5.0, != 5.0.0", "= 4.4.0", "5.0.0", (6, 7)),
            ("= 4.4.0", "~> 4.4", "4.0.0", (6, 7)),
        ]:
            with self.subTest(component=component, gemfile=gemfile, version=version), tempfile.TemporaryDirectory() as tmp:
                work = Path(tmp)
                snapshot = work / "snapshot"
                snapshot.mkdir()
                (snapshot / "Gemfile.lock").write_text(f"""GIT
  remote: https://example.invalid/component.git
  revision: {'a' * 40}
  specs:
    example-component (1)
      nitro_intelligence ({component})

GEM
  remote: https://rubygems.org/
  specs:
    nitro_intelligence (4.4.0)

PLATFORMS
  ruby

DEPENDENCIES
  example-component!
  nitro_intelligence ({gemfile})

BUNDLED WITH
   {bundler}
""")
                metadata = json.dumps({"version": version, "ruby": [">= 0"], "dependencies": {}}).encode()
                run = resolve(work, snapshot, bundler, metadata)
                self.assertIn(run.returncode, expected_codes, run.stdout + run.stderr)
                if run.returncode == 0:
                    self.assertIn(f"    nitro_intelligence ({version})", (work / "Gemfile.lock").read_text())

    def test_targeted_update_on_two_revisions(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            repo = root / "repo"
            repo.mkdir()

            def git(*args):
                return subprocess.check_output(["git", "-C", repo, *args], text=True).strip()

            git("init", "-q")
            version = repo / "lib/nitro_intelligence/version.rb"
            version.parent.mkdir(parents=True)
            version.write_text(VERSION)
            gemspec = repo / "nitro_intelligence.gemspec"
            gemspec.write_text(GEMSPEC)
            revisions = {}
            for requirement, expected in CANDIDATES:
                (repo / "dependencies.rb").write_text(f"REQUIREMENTS = {{'rspec-support' => ['{requirement}']}}\n")
                git("add", ".")
                git("-c", "user.name=CI", "-c", "user.email=ci@example.org",
                    "-c", "commit.gpgsign=false", "commit", "-qm", "Change the candidate")
                revisions[git("rev-parse", "HEAD")] = expected
            self.assertEqual(len(revisions), len(CANDIDATES))

            snapshot = root / "snapshot"
            ruby, bundler = subprocess.check_output(
                ["ruby", "-rbundler", "-e", "puts RUBY_VERSION, Bundler::VERSION"], text=True).splitlines()
            write_snapshot(snapshot, ruby, bundler)
            for sha, expected in revisions.items():
                work = root / sha
                work.mkdir()
                git("checkout", "-q", "--detach", sha)
                raw = work / "raw.json"
                subprocess.run(["ruby", CANDIDATE_DIR / "load_gemspec.rb", raw], cwd=repo, check=True)
                with raw.open("rb") as stream:
                    metadata = subprocess.check_output([sys.executable, CANDIDATE_DIR / "candidate.py"], stdin=stream)
                self.assertEqual(set(json.loads(metadata)["dependencies"]), {"rspec-support"})
                self.assertEqual(json.loads(metadata)["ruby"], [">= 3.3"])
                run = resolve(work, snapshot, bundler, metadata)
                self.assertEqual(run.returncode, expected, run.stdout + run.stderr)
                if expected == 0:
                    lock = (work / "Gemfile.lock").read_text()
                    self.assertIn("    nitro_intelligence (2.0.0)", lock)
                    self.assertIn("    rspec-support (3.13.0)", lock)
                    self.assertIn("    rspec-core (3.13.0)", lock)
                    self.assertIn("    rake (13.2.1)", lock)
                    self.assertIn("  remote: https://rubygems.org/", lock)
                    self.assertIn("  remote: stubs", lock)
                    self.assertIn("    example-component (1)", lock)
                    self.assertIn("    example-app (1)", lock)
                    self.assertNotIn("example-windows-only", lock)
                    self.assertNotIn("example.invalid", lock)
                else:
                    self.assertIn("rspec-support", run.stderr)
                    # A conflict leaves Bundler's starting lockfile in the working directory.
                    self.assertEqual((work / "Gemfile.lock").read_bytes(), (snapshot / "Gemfile.lock").read_bytes())

            gemspec.rename(repo / "linked.rb")
            gemspec.symlink_to("linked.rb")
            result = subprocess.run(["ruby", CANDIDATE_DIR / "load_gemspec.rb", root / "linked.json"], cwd=repo)
            self.assertEqual(result.returncode, 2)


if __name__ == "__main__":
    unittest.main()
