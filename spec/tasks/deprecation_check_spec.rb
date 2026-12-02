require_relative "../../tasks/deprecation_check"

RSpec.describe DeprecationCheck do
  let(:deprecator) do
    <<~RUBY
      module NitroIntelligence
        def self.deprecator
          @deprecator ||= ActiveSupport::Deprecation.new("6.0", "nitro_intelligence")
        end
      end
    RUBY
  end

  let(:deprecated_method) do
    <<~RUBY
      module NitroIntelligence
        class Assistants
          def await_run(thread_id:)
            NitroIntelligence.deprecator.warn(
              "#await_run is deprecated and is removed " \\
              "in a future major release; use #run(...).reply"
            )
          end
        end
      end
    RUBY
  end

  def problems(version:, previous_version:, sources:, previous_sources: sources)
    described_class.problems(version:, previous_version:, sources:, previous_sources:)
  end

  describe ".deprecations" do
    it "names a warning by the method it is in, and a declaration by the methods it names" do
      deprecations = described_class.deprecations(
        "lib/a.rb" => deprecated_method,
        "lib/b.rb" => <<~RUBY
          module NitroIntelligence
            class Client
              deprecate :old, :older, deprecator: NitroIntelligence.deprecator

              def self.build
                deprecator.warn("Client.build is deprecated")
              end
            end
          end
        RUBY
      )

      expect(deprecations.map { |deprecation| [deprecation.id, deprecation.path, deprecation.line] }).to contain_exactly(
        ["NitroIntelligence::Assistants#await_run", "lib/a.rb", 4],
        ["NitroIntelligence::Client#old", "lib/b.rb", 3],
        ["NitroIntelligence::Client#older", "lib/b.rb", 3],
        ["NitroIntelligence::Client.build", "lib/b.rb", 6]
      )
    end

    it "reads past keyword splats in calls that are not deprecations" do
      expect(described_class.deprecations("lib/a.rb" => <<~RUBY)).to be_empty
        class Foo
          def bar(**options)
            warn("bar", **options)
          end
        end
      RUBY
    end

    it "ignores warn calls on anything but a deprecator" do
      expect(described_class.deprecations("lib/a.rb" => <<~RUBY)).to be_empty
        class Foo
          def bar
            NitroIntelligence.logger.warn("removed in 1.0")
            warn("removed in 1.0")
          end
        end
      RUBY
    end
  end

  describe ".deprecator_horizons" do
    it "fails on a horizon it cannot read" do
      expect { described_class.deprecator_horizons("lib/d.rb" => 'ActiveSupport::Deprecation.new(HORIZON, "x")') }
        .to raise_error(ArgumentError, %r{lib/d.rb:1: the deprecator's horizon is not a string literal})
    end
  end

  describe ".problems" do
    it "passes deprecations whose removal is still ahead" do
      expect(problems(version: "5.0.0", previous_version: "4.3.2",
                      sources: { "lib/deprecator.rb" => deprecator, "lib/new.rb" => deprecated_method },
                      previous_sources: { "lib/deprecator.rb" => deprecator })).to be_empty
    end

    it "fails a deprecator whose horizon the release reaches" do
      expect(problems(version: "6.0.0", previous_version: "5.4.1",
                      sources: { "lib/deprecator.rb" => deprecator }, previous_sources: {})).to contain_exactly(
                        "lib/deprecator.rb:3: ActiveSupport::Deprecation.new names 6.0 as its removal, and this release is 6.0.0"
                      )
    end

    it "fails a deprecation whose message names a removal version the release reaches, in any release" do
      source = deprecated_method.sub("in a future major release", "in 4.4")

      expect(problems(version: "4.4.0", previous_version: "4.3.2", sources: { "lib/a.rb" => source })).to contain_exactly(
        "lib/a.rb:4: NitroIntelligence::Assistants#await_run names 4.4 as its removal, and this release is 4.4.0"
      )
    end

    it "fails a major release that still carries a deprecation an earlier release shipped" do
      expect(problems(version: "5.0.0", previous_version: "4.3.2", sources: { "lib/a.rb" => deprecated_method })).to contain_exactly(
        "lib/a.rb:4: NitroIntelligence::Assistants#await_run was deprecated in 4.3.2 or earlier, and major release 5.0.0 still warns of it"
      )
    end

    it "lets a minor release carry a deprecation an earlier release shipped" do
      expect(problems(version: "4.4.0", previous_version: "4.3.2", sources: { "lib/a.rb" => deprecated_method })).to be_empty
    end

    it "follows a deprecation to another file and line" do
      moved = "# Moved.\n\n#{deprecated_method}"

      expect(problems(version: "5.0.0", previous_version: "4.3.2", sources: { "lib/b.rb" => moved },
                      previous_sources: { "lib/a.rb" => deprecated_method })).to contain_exactly(
                        a_string_starting_with("lib/b.rb:6: NitroIntelligence::Assistants#await_run was deprecated")
                      )
    end
  end
end
