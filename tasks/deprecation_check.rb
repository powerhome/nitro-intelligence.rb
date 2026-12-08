require "English"
require "prism"
require "rubygems"

# The check behind `rake deprecations`, which the release PR runs once release-please has set the
# version it releases. It enforces decision 1
# (docs/decisions/0001-deprecations-are-removed-in-the-next-major-release.md): a major release fails
# when it still ships a deprecation that the previous release shipped, matched by the method it
# deprecates. Deprecations added since the previous release pass, and minor and patch releases pass.
#
# A deprecation is a deprecator warning or `deprecate` declaration, or a YARD `@deprecated` tag on a
# method or `@!method` directive.
module DeprecationCheck
  # A deprecation in the source: `id` is the method or warning it deprecates, the same across
  # releases however the file around it moves.
  Deprecation = Data.define(:id, :path, :line)

  # Calls that warn of, or declare, a deprecation through a deprecator.
  DEPRECATOR_METHODS = %i[warn deprecate deprecate_methods deprecation_warning].freeze

  # What is wrong with releasing `version` after `previous_version`, as messages. `sources` and
  # `previous_sources` map each Ruby file's path to its source, as of this release and the previous
  # one.
  def self.problems(version:, previous_version:, sources:, previous_sources:)
    return [] unless Gem::Version.new(version).segments.first > Gem::Version.new(previous_version).segments.first

    released = deprecations(previous_sources).to_set(&:id)
    carried = deprecations(sources).select { |deprecation| released.include?(deprecation.id) }
    # A method can be deprecated by its warning and its YARD tag both; it is reported once.
    carried.uniq(&:id).map do |deprecation|
      "#{deprecation.path}:#{deprecation.line}: #{deprecation.id} was deprecated in #{previous_version} " \
        "or earlier, and major release #{version} still ships it"
    end
  end

  # The Ruby files under `lib` as of `ref`, a commit or tag, mapped from path to source.
  def self.sources_at(ref)
    paths = IO.popen(["git", "ls-tree", "-r", "--name-only", ref, "--", "lib"], &:read)
    raise "git ls-tree #{ref} failed" unless $CHILD_STATUS.success?

    paths.split("\n").grep(/\.rb\z/).to_h do |path|
      source = IO.popen(["git", "show", "#{ref}:#{path}"], &:read)
      raise "git show #{ref}:#{path} failed" unless $CHILD_STATUS.success?

      [path, source]
    end
  end

  # Every deprecation in `sources`.
  def self.deprecations(sources)
    sources.flat_map do |path, source|
      result = Prism.parse(source)
      visitor = DeprecationVisitor.new(path)
      result.value.accept(visitor)
      visitor.deprecations + visitor.documented(result.comments)
    end
  end

  # Finds deprecations, naming each by the module and method around it.
  class DeprecationVisitor < Prism::Visitor
    attr_reader :deprecations

    def initialize(path)
      super()
      @path = path
      @namespace = []
      @singleton = false
      @method = nil
      @deprecations = []
      @scopes = []
      @singletons = []
      @methods = {}
    end

    def visit_module_node(node)
      within_namespace(node) { super }
    end

    def visit_class_node(node)
      within_namespace(node) { super }
    end

    # `class << self` defines class methods, as `def self.name` does.
    def visit_singleton_class_node(node)
      return super unless node.expression.is_a?(Prism::SelfNode)

      @singletons << [node.location.start_line, node.location.end_line]
      previous = @singleton
      @singleton = true
      begin
        super
      ensure
        @singleton = previous
      end
    end

    def visit_def_node(node)
      previous = @method
      @method = "#{node.receiver || @singleton ? '.' : '#'}#{node.name}"
      @methods[node.location.start_line] = "#{@namespace.join('::')}#{@method}"
      super
    ensure
      @method = previous
    end

    def visit_call_node(node)
      record(node) if deprecation?(node)
      super
    end

    # Deprecations YARD documents: a `@deprecated` tag in the comment just above a method, or under
    # a `@!method` directive. Call after visiting, with the parse's comments.
    def documented(comments)
      blocks(comments).flat_map do |block|
        tagged_method(block) + tagged_directives(block)
      end
    end

  private

    def within_namespace(node)
      @namespace.push(node.constant_path.slice.delete_prefix("::"))
      @scopes << [node.location.start_line, node.location.end_line, @namespace.join("::")]
      yield
    ensure
      @namespace.pop
    end

    # Runs of comments on consecutive lines, each as [first line, [text of each line]].
    def blocks(comments)
      comments.slice_when { |a, b| b.location.start_line != a.location.start_line + 1 }.map do |run|
        [run.first.location.start_line, run.map { |comment| comment.slice.sub(/\A#\s?/, "") }]
      end
    end

    def tagged_method(block)
      first, lines = block
      id = @methods[first + lines.size]
      return [] unless id && lines.any? { |line| line.start_with?("@deprecated") }

      [Deprecation.new(id:, path: @path, line: first + lines.size)]
    end

    def tagged_directives(block)
      first, lines = block
      lines.each_with_index.filter_map do |line, index|
        name = line[/\A@!method\s+([\w?!=]+)/, 1]
        next unless name

        body = lines[(index + 1)..].take_while { |following| following.start_with?(" ") }
        next unless body.any? { |following| following.lstrip.start_with?("@deprecated") }

        line_number = first + index
        id = "#{namespace_at(line_number)}#{singleton_at?(line_number) ? '.' : '#'}#{name}"
        Deprecation.new(id:, path: @path, line: line_number)
      end
    end

    def singleton_at?(line)
      @singletons.any? { |first, last| line.between?(first, last) }
    end

    def namespace_at(line)
      @scopes.select { |first, last, _| line.between?(first, last) }.max_by { |first, _, _| first }&.last.to_s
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

    # A warning inside a method deprecates that method; `deprecate :name` and `deprecate old: :new`
    # declare the methods they name; a warning anywhere else is known by its message.
    def record(node)
      namespace = @namespace.join("::")
      named = @method ? [] : declared(Array(node.arguments&.arguments))
      ids = if named.any?
              named.map { |name| "#{namespace}#{@singleton ? '.' : '#'}#{name}" }
            elsif @method
              ["#{namespace}#{@method}"]
            else
              ["#{namespace}: #{strings(node).join}"]
            end
      ids.each { |id| @deprecations << Deprecation.new(id:, path: @path, line: node.location.start_line) }
    end

    # The methods a `deprecate` declaration names, positionally or as keywords, other than its
    # deprecator.
    def declared(arguments)
      pairs = arguments.grep(Prism::KeywordHashNode).flat_map(&:elements).grep(Prism::AssocNode)
      keyed = pairs.map(&:key).grep(Prism::SymbolNode).map(&:unescaped)
      positional = arguments.grep(Prism::SymbolNode).map(&:unescaped)
      (positional + keyed).uniq - ["deprecator"]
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
end
