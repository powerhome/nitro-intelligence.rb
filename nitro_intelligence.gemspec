require_relative "lib/nitro_intelligence/version"

Gem::Specification.new do |s|
  s.name        = "nitro_intelligence"
  s.version     = NitroIntelligence::VERSION
  s.authors     = ["Igor Artemenko"]
  s.email       = ["igor.artemenko@powerhrg.com"]
  s.homepage    = "https://github.com/powerhome/nitro-intelligence.rb"
  s.summary     = "Nitro Intelligence"
  s.description = "The Ruby client for Nitro Intelligence"
  s.license     = "MIT"

  # .yardopts and the guides it names ship too, so that RubyDoc.info builds the reference as
  # `bundle exec yard doc` does, without the private API.
  s.files = Dir["{app,config,db,lib}/**/*"] +
            ["Rakefile", ".yardopts", "docs/README.md", "docs/ASSISTANTS.md", "docs/CHANGELOG.md"]

  s.required_ruby_version = ">= 3.3"

  # Configuration uses ActiveSupport::Configurable, slated for removal in Rails 8.2.
  s.add_dependency "activesupport", ">= 7.1", "< 8.2"
  # MiniMagick 4 requires benchmark at load time. Ruby 4 needs it in the bundle.
  s.add_dependency "benchmark", "0.5.0"
  # Active Support 7.1 through 8.0 pass quirks_mode to JSON.generate. JSON 3 rejects it.
  s.add_dependency "json", "< 3"
  s.add_dependency "langfuse-rb", "0.12.4"
  s.add_dependency "mini_magick", ">= 4.10", "< 6"
  # 0.86 is the earliest version exposing `last_response` - the HTTP metadata the
  # gateway reports cost in - on every response, the binary ones text-to-speech
  # returns included. On anything older the cost is silently never recorded.
  # Both 0.x and 1.x are allowed, so each application moves to openai 1.x when it
  # chooses; CI runs the suite at the floor as well as at the locked version.
  s.add_dependency "openai", ">= 0.86", "< 2"
  # BatchSpanProcessor overrides private SDK internals verified on 1.10.0-1.13.1.
  # Recheck those internals and the flush specs before raising this ceiling.
  s.add_dependency "opentelemetry-sdk", ">= 1.10", "< 1.15"
  s.metadata["rubygems_mfa_required"] = "true"
end
