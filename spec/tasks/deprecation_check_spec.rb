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

    it "names a method defined in class << self as a class method" do
      deprecations = described_class.deprecations("lib/a.rb" => <<~RUBY)
        class Client
          class << self
            def run
              NitroIntelligence.deprecator.warn("Client.run is deprecated")
            end
          end
        end
      RUBY

      expect(deprecations.map(&:id)).to eq(["Client.run"])
    end

    it "names the methods a deprecate declaration gives as keywords, but not its deprecator" do
      deprecations = described_class.deprecations("lib/a.rb" => <<~RUBY)
        class Client
          deprecate :gone, old: :run, deprecator: NitroIntelligence.deprecator
        end
      RUBY

      expect(deprecations.map(&:id)).to contain_exactly("Client#gone", "Client#old")
    end

    it "reads YARD @deprecated tags on methods and @!method directives, with their removal version" do
      deprecations = described_class.deprecations("lib/a.rb" => <<~RUBY)
        module NitroIntelligence
          class Assistant
            # Runs it.
            #
            # @deprecated Use {#run}`(...).reply`.
            #   Removed in 5.0.
            # @return [String, nil]
            def await_run; end

            # @!method pending(thread_id:)
            #   @deprecated (see Assistants#pending)
            # @!method current(thread_id:)
            #   @return [Array]
            delegate :pending, :current, to: :client

            # Current.
            def live; end
          end
        end
      RUBY

      expect(deprecations.map { |deprecation| [deprecation.id, deprecation.line, deprecation.horizons] }).to contain_exactly(
        ["NitroIntelligence::Assistant#await_run", 8, ["5.0"]],
        ["NitroIntelligence::Assistant#pending", 10, []]
      )
    end

    it "keeps a directive tag's continuation lines, and names a directive in class << self as a class method" do
      deprecations = described_class.deprecations("lib/a.rb" => <<~RUBY)
        class Client
          class << self
            # @!method run
            #   @deprecated Use call.
            #     Removed in 4.5.
            delegate :run, to: :backend
          end
        end
      RUBY

      expect(deprecations.map { |deprecation| [deprecation.id, deprecation.horizons] }).to eq([["Client.run", ["4.5"]]])
    end

    it "gives each method a deprecate declaration names the removal version of its own message" do
      deprecations = described_class.deprecations("lib/a.rb" => <<~RUBY)
        class Client
          deprecate :gone, legacy: :run, slower: "removed in 6.0", deprecator: NitroIntelligence.deprecator
        end
      RUBY

      expect(deprecations.to_h { |deprecation| [deprecation.id, deprecation.horizons] }).to eq(
        "Client#gone" => [], "Client#legacy" => [], "Client#slower" => ["6.0"]
      )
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

    it "matches a removal version at the start of a sentence" do
      source = deprecated_method.sub("in a future major release", "soon. Removed in 4.4.")

      expect(problems(version: "4.4.0", previous_version: "4.3.2", sources: { "lib/a.rb" => source })).to contain_exactly(
        a_string_including("names 4.4 as its removal")
      )
    end

    it "reads a deprecator spelled with a leading ::" do
      source = deprecator.sub("ActiveSupport::", "::ActiveSupport::")

      expect(problems(version: "6.0.0", previous_version: "5.4.1", sources: { "lib/d.rb" => source }, previous_sources: {}))
        .to contain_exactly(a_string_including("names 6.0 as its removal"))
    end

    it "takes a horizon in words as due at the next major release" do
      source = deprecator.sub('"6.0"', '"a future major release"')
      sources = { "lib/d.rb" => source, "lib/a.rb" => deprecated_method }

      expect(problems(version: "4.3.3", previous_version: "4.3.2", sources:)).to be_empty
      expect(problems(version: "5.0.0", previous_version: "4.3.2", sources:)).to contain_exactly(
        a_string_including("NitroIntelligence::Assistants#await_run was deprecated in 4.3.2")
      )
    end

    it "lets a major release keep a deprecation that promised a later version, until that version" do
      source = deprecated_method.sub("in a future major release", "in 6.0")

      expect(problems(version: "5.0.0", previous_version: "4.3.2", sources: { "lib/a.rb" => source })).to be_empty
      expect(problems(version: "6.0.0", previous_version: "5.4.1", sources: { "lib/a.rb" => source })).to include(
        a_string_including("names 6.0 as its removal")
      )
    end

    it "lets a major release keep deprecations the deprecator's horizon promises to a later version" do
      sources = { "lib/d.rb" => deprecator, "lib/a.rb" => deprecated_method }

      expect(problems(version: "5.0.0", previous_version: "4.3.2", sources:)).to be_empty
    end

    it "keeps a promise any record of a method makes, though another record of it names no version" do
      source = <<~RUBY
        class Client
          # @deprecated Use the replacement.
          def run
            NitroIntelligence.deprecator.warn("Client#run is deprecated and removed in 6.0")
          end
        end
      RUBY

      expect(problems(version: "5.0.0", previous_version: "4.4.0", sources: { "lib/a.rb" => source })).to be_empty
    end

    it "keeps the latest removal promised, whether the previous release published it or this one makes it" do
      published = deprecated_method.sub("in a future major release", "in 6.0")

      expect(problems(version: "5.0.0", previous_version: "4.4.0", sources: { "lib/a.rb" => deprecated_method },
                      previous_sources: { "lib/a.rb" => published })).to be_empty
      expect(problems(version: "5.0.0", previous_version: "4.4.0", sources: { "lib/a.rb" => published },
                      previous_sources: { "lib/a.rb" => deprecated_method })).to be_empty
    end

    it "fails a deprecation whose (see ...) names a method the release no longer has, in any release" do
      wrapper = <<~RUBY
        module NitroIntelligence
          class Assistant
            # @!method tool_calls_pending_review(thread_id:)
            #   @deprecated (see Assistants#tool_calls_pending_review)
            delegate :tool_calls_pending_review, to: :client
          end
        end
      RUBY
      target = <<~RUBY
        module NitroIntelligence
          class Assistants
            # @deprecated Use under_review.
            def tool_calls_pending_review(thread_id:); end
          end
        end
      RUBY

      expect(problems(version: "4.4.1", previous_version: "4.4.0",
                      sources: { "lib/a.rb" => wrapper, "lib/b.rb" => target })).to be_empty
      expect(problems(version: "4.4.1", previous_version: "4.4.0", sources: { "lib/a.rb" => wrapper },
                      previous_sources: { "lib/a.rb" => wrapper, "lib/b.rb" => target })).to contain_exactly(
                        "lib/a.rb:3: NitroIntelligence::Assistant#tool_calls_pending_review is deprecated as " \
                        "Assistants#tool_calls_pending_review, which this release no longer has"
                      )
    end

    it "takes the removal promised by the deprecation a (see ...) tag refers to" do
      wrapper = <<~RUBY
        class Assistant
          # @!method pending
          #   @deprecated (see Assistants#pending)
          delegate :pending, to: :client
        end
      RUBY
      target = <<~RUBY
        class Assistants
          # @deprecated Use under_review. Removed in 6.0.
          def pending; end
        end
      RUBY
      sources = { "lib/a.rb" => wrapper, "lib/b.rb" => target }

      expect(problems(version: "5.0.0", previous_version: "4.4.0", sources:)).to be_empty
    end

    it "fails a major release that keeps a method documented as deprecated" do
      source = <<~RUBY
        class Assistant
          # @deprecated Use {#run}.
          def await_run; end
        end
      RUBY

      expect(problems(version: "5.0.0", previous_version: "4.3.2", sources: { "lib/a.rb" => source })).to contain_exactly(
        a_string_including("Assistant#await_run was deprecated in 4.3.2")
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
