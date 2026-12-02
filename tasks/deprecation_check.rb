require "English"
require "prism"
require "rubygems"

# The check behind `rake deprecations`, which the release PR runs once release-please has set the
# version it releases. A deprecation promises its removal: a release fails the check when a
# deprecation it ships names a removal version the release has reached, and a major release fails
# it when it still ships a deprecation that an earlier release already carried, since a major is
# where deprecations are removed.
module DeprecationCheck
  # A deprecation in the source: `id` is the method or warning it deprecates, the same across
  # releases however the file around it moves.
  Deprecation = Data.define(:id, :path, :line, :horizons)

  # A removal version a deprecation message names, as in "is removed in 5.0".
  REMOVAL_VERSION = /\bremoved (?:in|from) (?:nitro_intelligence )?v?(\d+(?:\.\d+)*)/

  # Calls that warn of, or declare, a deprecation through a deprecator.
  DEPRECATOR_METHODS = %i[warn deprecate deprecate_methods deprecation_warning].freeze

  # What is wrong with releasing `version` after `previous_version`, as messages. `sources` and
  # `previous_sources` map each Ruby file's path to its source, as of this release and the previous
  # one.
  def self.problems(version:, previous_version:, sources:, previous_sources:)
    version = Gem::Version.new(version)
    current = deprecations(sources)
    reached = (current + deprecator_horizons(sources)).flat_map do |deprecation|
      deprecation.horizons.select { |horizon| Gem::Version.new(horizon) <= version }.map do |horizon|
        "#{deprecation.path}:#{deprecation.line}: #{deprecation.id} names #{horizon} as its removal, " \
          "and this release is #{version}"
      end
    end
    reached + carried(version, Gem::Version.new(previous_version), current, deprecations(previous_sources))
  end

  # Deprecations an earlier release shipped that a major release still carries.
  def self.carried(version, previous_version, current, previous)
    return [] unless version.segments.first > previous_version.segments.first

    released = previous.to_set(&:id)
    current.select { |deprecation| released.include?(deprecation.id) }.map do |deprecation|
      "#{deprecation.path}:#{deprecation.line}: #{deprecation.id} was deprecated in #{previous_version} " \
        "or earlier, and major release #{version} still warns of it"
    end
  end

  # The Ruby files under `lib` as of `ref`, a commit or tag, mapped from path to source.
  def self.sources_at(ref)
    paths = IO.popen(["git", "ls-tree", "-r", "--name-only", ref, "--", "lib"], &:read)
    raise "git ls-tree #{ref} failed" unless $CHILD_STATUS.success?

    paths.split("\n").grep(/\.rb\z/).to_h do |path|
      [path, IO.popen(["git", "show", "#{ref}:#{path}"], &:read)]
    end
  end

  # Every deprecation in `sources`.
  def self.deprecations(sources)
    sources.flat_map do |path, source|
      visitor = DeprecationVisitor.new(path)
      Prism.parse(source).value.accept(visitor)
      visitor.deprecations
    end
  end

  # Every `ActiveSupport::Deprecation.new(horizon, ...)` in `sources`, whose horizon each of its
  # warnings names as the version it is removed in.
  def self.deprecator_horizons(sources)
    sources.flat_map do |path, source|
      visitor = DeprecatorVisitor.new(path)
      Prism.parse(source).value.accept(visitor)
      visitor.deprecators
    end
  end

  # Finds deprecations, naming each by the module and method around it.
  class DeprecationVisitor < Prism::Visitor
    attr_reader :deprecations

    def initialize(path)
      super()
      @path = path
      @namespace = []
      @method = nil
      @deprecations = []
    end

    def visit_module_node(node)
      within_namespace(node.constant_path.slice) { super }
    end

    def visit_class_node(node)
      within_namespace(node.constant_path.slice) { super }
    end

    def visit_def_node(node)
      previous = @method
      @method = "#{node.receiver ? '.' : '#'}#{node.name}"
      super
    ensure
      @method = previous
    end

    def visit_call_node(node)
      record(node) if deprecation?(node)
      super
    end

  private

    def within_namespace(name)
      @namespace.push(name)
      yield
    ensure
      @namespace.pop
    end

    def deprecation?(node)
      return false unless DEPRECATOR_METHODS.include?(node.name)

      (node.receiver.is_a?(Prism::CallNode) && node.receiver.name == :deprecator) ||
        keyword_argument?(node, :deprecator)
    end

    def keyword_argument?(node, name)
      Array(node.arguments&.arguments).any? do |argument|
        argument.is_a?(Prism::KeywordHashNode) &&
          argument.elements.any? do |element|
            key = element.is_a?(Prism::AssocNode) && element.key
            key.is_a?(Prism::SymbolNode) && key.unescaped == name.to_s
          end
      end
    end

    def record(node)
      namespace = @namespace.join("::")
      texts = strings(node)
      # Joined, since a message split across adjacent literals can split the removal version too.
      horizons = texts.join.scan(REMOVAL_VERSION).flatten
      ids(node, namespace, texts).each do |id|
        @deprecations << Deprecation.new(id:, path: @path, line: node.location.start_line, horizons:)
      end
    end

    # A warning inside a method deprecates that method; `deprecate :name` declares the methods it
    # names; a warning anywhere else is known by its message.
    def ids(node, namespace, texts)
      return ["#{namespace}#{@method}"] if @method

      names = Array(node.arguments&.arguments).grep(Prism::SymbolNode).map(&:unescaped)
      return names.map { |name| "#{namespace}##{name}" } if names.any?

      ["#{namespace}: #{texts.join}"]
    end

    def strings(node)
      found = []
      queue = [node]
      until queue.empty?
        current = queue.shift
        found << current.unescaped if current.is_a?(Prism::StringNode)
        queue.concat(current.compact_child_nodes)
      end
      found
    end
  end

  # Finds the deprecators the gem builds, with the horizon each names.
  class DeprecatorVisitor < Prism::Visitor
    attr_reader :deprecators

    def initialize(path)
      super()
      @path = path
      @deprecators = []
    end

    def visit_call_node(node)
      if node.name == :new && node.receiver&.slice == "ActiveSupport::Deprecation"
        horizon = node.arguments&.arguments&.first
        # Anything but a literal would pass unread, leaving the horizon unchecked.
        unless horizon.is_a?(Prism::StringNode)
          raise ArgumentError, "#{@path}:#{node.location.start_line}: the deprecator's horizon is not a string " \
                               "literal, so the check cannot read it"
        end

        @deprecators << Deprecation.new(id: "ActiveSupport::Deprecation.new", path: @path,
                                        line: node.location.start_line, horizons: [horizon.unescaped])
      end
      super
    end
  end
end
