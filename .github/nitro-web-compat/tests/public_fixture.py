"""Public nitro-web snapshot and candidate requirements used by the verifier tests."""

# Support 3.13 requires moving the consumer's rspec-core. Support 3.11 conflicts with it (Bundler::SolveFailure, exit 6).
CANDIDATES = (("= 3.13.0", 0), ("= 3.11.0", 6))


def write_snapshot(snapshot, ruby, bundler):
    snapshot.mkdir(mode=0o700)
    (snapshot / ".ruby-version").write_text(ruby + "\n")
    # Bundler lists the Windows-only root under DEPENDENCIES without a spec on this platform.
    (snapshot / "Gemfile.lock").write_text(f"""GIT
  remote: https://example.invalid/component.git
  revision: {'a' * 40}
  specs:
    example-component (1)
      nitro_intelligence (= 1)
      rspec-core (>= 3.12, <= 3.13.0)

PATH
  remote: absent
  specs:
    example-app (1)
      example-component
      nitro_intelligence (= 1)

GEM
  remote: https://rubygems.org/
  specs:
    nitro_intelligence (1)
      rspec-support (~> 3.12.0)
    rake (13.2.1)
    rspec-core (3.12.0)
      rspec-support (~> 3.12.0)
    rspec-support (3.12.0)

PLATFORMS
  ruby

DEPENDENCIES
  example-app!
  example-component!
  example-windows-only
  nitro_intelligence (= 1)
  rake

BUNDLED WITH
   {bundler}
""")
