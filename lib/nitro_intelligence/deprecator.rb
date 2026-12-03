require "active_support/deprecation"
require "nitro_intelligence/version"

module NitroIntelligence
  # Removed in the next major release. A Rails host has it registered with its own deprecators by
  # the Railtie, so its `config.active_support` deprecation settings (log, raise, silence) apply;
  # elsewhere it warns on stderr.
  #
  # Its horizon is the major after this gem's own version, the release that removes whatever this
  # one deprecates (decision 1), so a warning interpolating it names that release.
  def self.deprecator
    @deprecator ||= ActiveSupport::Deprecation.new(
      "#{Gem::Version.new(VERSION).segments.first + 1}.0", "nitro_intelligence"
    )
  end
end
