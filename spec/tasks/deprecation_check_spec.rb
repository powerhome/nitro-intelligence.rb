require_relative "../../tasks/deprecation_check"

RSpec.describe DeprecationCheck do
  let(:deprecated_method) do
    <<~RUBY
      module NitroIntelligence
        class Assistants
          def await_run(thread_id:)
            NitroIntelligence.deprecator.warn(
              "#await_run is deprecated and is removed " \\
              "in the next major release; use #run(...).reply"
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

    it "names a warning outside any method by its message" do
      deprecations = described_class.deprecations("lib/a.rb" => <<~RUBY)
        module NitroIntelligence
          deprecator.warn("LEGACY is deprecated")
        end
      RUBY

      expect(deprecations.map(&:id)).to eq(["NitroIntelligence: LEGACY is deprecated"])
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

    it "keeps naming class methods in class << self after a nested class << of another object" do
      deprecations = described_class.deprecations("lib/a.rb" => <<~RUBY)
        class Client
          class << self
            class << Object.new
              def other; end
            end

            def run
              NitroIntelligence.deprecator.warn("Client.run is deprecated")
            end
          end
        end
      RUBY

      expect(deprecations.map(&:id)).to eq(["Client.run"])
    end

    it "names the methods a deprecate declaration in class << self as class methods" do
      deprecations = described_class.deprecations("lib/a.rb" => <<~RUBY)
        class Client
          class << self
            deprecate :old, deprecator: NitroIntelligence.deprecator
          end
        end
      RUBY

      expect(deprecations.map(&:id)).to eq(["Client.old"])
    end

    it "names the methods a deprecate declaration gives as keywords, but not its deprecator" do
      deprecations = described_class.deprecations("lib/a.rb" => <<~RUBY)
        class Client
          deprecate :gone, old: :run, deprecator: NitroIntelligence.deprecator
        end
      RUBY

      expect(deprecations.map(&:id)).to contain_exactly("Client#gone", "Client#old")
    end

    it "reads YARD @deprecated tags on methods and @!method directives" do
      deprecations = described_class.deprecations("lib/a.rb" => <<~RUBY)
        module NitroIntelligence
          class Assistant
            # Runs it.
            #
            # @deprecated Use {#run}`(...).reply`.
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

      expect(deprecations.map { |deprecation| [deprecation.id, deprecation.line] }).to contain_exactly(
        ["NitroIntelligence::Assistant#await_run", 7],
        ["NitroIntelligence::Assistant#pending", 9]
      )
    end

    it "names a directive in class << self as a class method" do
      deprecations = described_class.deprecations("lib/a.rb" => <<~RUBY)
        class Client
          class << self
            # @!method run
            #   @deprecated Use call.
            delegate :run, to: :backend
          end
        end
      RUBY

      expect(deprecations.map(&:id)).to eq(["Client.run"])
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

  describe ".problems" do
    it "fails a major release that still ships a deprecation the previous release shipped" do
      expect(problems(version: "5.0.0", previous_version: "4.4.0", sources: { "lib/a.rb" => deprecated_method })).to contain_exactly(
        "lib/a.rb:4: NitroIntelligence::Assistants#await_run was deprecated in 4.4.0 or earlier, " \
        "and major release 5.0.0 still ships it"
      )
    end

    it "fails a major release that keeps a method documented as deprecated" do
      source = <<~RUBY
        class Assistant
          # @deprecated Use {#run}.
          def await_run; end
        end
      RUBY

      expect(problems(version: "5.0.0", previous_version: "4.4.0", sources: { "lib/a.rb" => source })).to contain_exactly(
        a_string_including("Assistant#await_run was deprecated in 4.4.0")
      )
    end

    it "reports a method deprecated by both its warning and its YARD tag once" do
      source = <<~RUBY
        class Client
          # @deprecated Use the replacement.
          def run
            NitroIntelligence.deprecator.warn("Client#run is deprecated")
          end
        end
      RUBY

      expect(problems(version: "5.0.0", previous_version: "4.4.0", sources: { "lib/a.rb" => source }).size).to eq(1)
    end

    it "lets a major release ship a deprecation added since the previous release" do
      expect(problems(version: "5.0.0", previous_version: "4.4.0", sources: { "lib/a.rb" => deprecated_method },
                      previous_sources: {})).to be_empty
    end

    it "lets minor and patch releases carry a deprecation an earlier release shipped" do
      sources = { "lib/a.rb" => deprecated_method }

      expect(problems(version: "4.5.0", previous_version: "4.4.0", sources:)).to be_empty
      expect(problems(version: "4.4.1", previous_version: "4.4.0", sources:)).to be_empty
    end

    it "passes a major release that removed what the previous release deprecated" do
      expect(problems(version: "5.0.0", previous_version: "4.4.0", sources: {},
                      previous_sources: { "lib/a.rb" => deprecated_method })).to be_empty
    end

    it "follows a deprecation to another file and line" do
      moved = "# Moved.\n\n#{deprecated_method}"

      expect(problems(version: "5.0.0", previous_version: "4.4.0", sources: { "lib/b.rb" => moved },
                      previous_sources: { "lib/a.rb" => deprecated_method })).to contain_exactly(
                        a_string_starting_with("lib/b.rb:6: NitroIntelligence::Assistants#await_run was deprecated")
                      )
    end
  end
end
