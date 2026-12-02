require "English"
require "prism"
require "rubygems"

# The check behind `rake deprecations`, which the release PR runs once release-please has set the
# version it releases. A deprecation promises its removal: a release fails the check when a
# deprecation it ships names a removal version the release has reached, and a major release fails
# it when it still ships a deprecation that an earlier release already carried, since a major is
# where deprecations are removed. A deprecation that promises a later version keeps that promise
# instead, and may stay until that version: the latest promise counts, whether the previous release
# published it or this one makes it, in a warning, a YARD tag, a deprecation its tag refers to with
# `(see ...)`, or the deprecator's horizon. A deprecation whose `(see ...)` names a method the
# release no longer has fails in any release.
#
# A deprecation is a deprecator warning or `deprecate` declaration, or a YARD `@deprecated` tag on a
# method or `@!method` directive.
module DeprecationCheck
  # A deprecation in the source: `id` is the method or warning it deprecates, the same across
  # releases however the file around it moves.
  # `see` is the method a YARD `@deprecated (see ...)` tag refers to, if any.
  Deprecation = Data.define(:id, :path, :line, :horizons, :see) do
    def initialize(id:, path:, line:, horizons:, see: nil)
      super
    end
  end

  # A removal version a deprecation message names, as in "is removed in 5.0".
  REMOVAL_VERSION = /\bremoved (?:in|from) (?:nitro_intelligence )?v?(\d+(?:\.\d+)*)/i

  # A horizon that is a version, rather than words such as "a future major release".
  VERSION = /\A\d+(?:\.\d+)*\z/

  # Calls that warn of, or declare, a deprecation through a deprecator.
  DEPRECATOR_METHODS = %i[warn deprecate deprecate_methods deprecation_warning].freeze

  # What is wrong with releasing `version` after `previous_version`, as messages. `sources` and
  # `previous_sources` map each Ruby file's path to its source, as of this release and the previous
  # one.
  def self.problems(version:, previous_version:, sources:, previous_sources:)
    version = Gem::Version.new(version)
    current, defined = scan(sources)
    previous, = scan(previous_sources)
    deprecators = deprecator_horizons(sources)
    promised = versions(deprecators + deprecator_horizons(previous_sources))
    (reached(version, current + deprecators) +
      carried(version, Gem::Version.new(previous_version), current, previous, promised:) +
      dangling(current, defined)).uniq
  end

  # The versions among `deprecations`' horizons.
  def self.versions(deprecations)
    deprecations.flat_map(&:horizons).grep(VERSION).map { |horizon| Gem::Version.new(horizon) }
  end

  # Deprecations whose removal version `version` has reached.
  def self.reached(version, deprecations)
    # A method can be deprecated by its warning and its YARD tag both; it is reported once.
    due = deprecations.flat_map do |deprecation|
      versions([deprecation]).select { |horizon| horizon <= version }.map { |horizon| [deprecation, horizon] }
    end
    due.uniq { |deprecation, horizon| [deprecation.id, horizon] }.map do |deprecation, horizon|
      "#{deprecation.path}:#{deprecation.line}: #{deprecation.id} names #{horizon} as its removal, " \
        "and this release is #{version}"
    end
  end

  # Deprecated methods an earlier release shipped that a major release still carries, other than
  # those promised a later version: by any record of the method, in either release, by what their
  # tags refer to, or by the deprecator's horizon (`promised`).
  def self.carried(version, previous_version, current, previous, promised: [])
    return [] unless version.segments.first > previous_version.segments.first

    released = previous.group_by(&:id)
    current.group_by(&:id).filter_map do |id, records|
      next unless released.key?(id)

      related = records + released[id] + referenced(records + released[id], current + previous)
      next if (versions(related) + promised).any? { |horizon| horizon > version }

      "#{records.first.path}:#{records.first.line}: #{id} was deprecated in #{previous_version} or earlier, " \
        "and major release #{version} still warns of it"
    end
  end

  # Deprecations whose `(see ...)` tag names a method this release does not have.
  def self.dangling(deprecations, defined)
    missing = deprecations.select(&:see).reject { |deprecation| defined.any? { |id| refers?(deprecation.see, id) } }
    missing.map do |deprecation|
      "#{deprecation.path}:#{deprecation.line}: #{deprecation.id} is deprecated as #{deprecation.see}, " \
        "which this release no longer has"
    end
  end

  # The deprecations among `all` that `records`' tags refer to.
  def self.referenced(records, all)
    targets = records.filter_map(&:see)
    all.select { |deprecation| targets.any? { |target| refers?(target, deprecation.id) } }
  end

  # Whether `reference`, as written in a YARD tag, names the method `id`, which is fully qualified.
  def self.refers?(reference, id)
    id == reference || id.end_with?("::#{reference}")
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
    scan(sources).first
  end

  # The deprecations in `sources`, and every method they define or document.
  def self.scan(sources)
    found = sources.map do |path, source|
      result = Prism.parse(source)
      visitor = DeprecationVisitor.new(path)
      result.value.accept(visitor)
      documented = visitor.documented(result.comments)
      [visitor.deprecations + documented, visitor.defined]
    end
    [found.flat_map(&:first), found.flat_map(&:last)]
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
      @singleton = false
      @method = nil
      @deprecations = []
      @scopes = []
      @singletons = []
      @methods = {}
      @directives = []
    end

    # Every method defined, or declared by a `@!method` directive, once `documented` has run.
    def defined
      @methods.values + @directives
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
      super
    ensure
      @singleton = previous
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
      tag = tag_text(lines)
      return [] unless id && tag

      [tagged(id, first + lines.size, tag)]
    end

    def tagged_directives(block)
      first, lines = block
      lines.each_with_index.filter_map do |line, index|
        name = line[/\A@!method\s+([\w?!=]+)/, 1]
        next unless name

        line_number = first + index
        id = "#{namespace_at(line_number)}#{singleton_at?(line_number) ? '.' : '#'}#{name}"
        @directives << id
        tag = tag_text(dedent(lines[(index + 1)..].take_while { |following| following.start_with?(" ") }))
        tagged(id, line_number, tag) if tag
      end
    end

    def tagged(id, line, tag)
      Deprecation.new(id:, path: @path, line:, horizons: tag.scan(REMOVAL_VERSION).flatten,
                      see: tag[/\A@deprecated\s+\(see\s+([^)\s]+)\)/, 1])
    end

    # A directive's body without the indentation its lines share, so a tag's own continuation lines
    # keep theirs.
    def dedent(lines)
      indent = lines.reject { |line| line.strip.empty? }.map { |line| line[/\A */].size }.min || 0
      lines.map { |line| line[indent..] || "" }
    end

    def singleton_at?(line)
      @singletons.any? { |first, last| line.between?(first, last) }
    end

    # The text of a `@deprecated` tag among `lines`, with the lines that continue it.
    def tag_text(lines)
      start = lines.index { |line| line.start_with?("@deprecated") }
      return unless start

      [lines[start], *lines[(start + 1)..].take_while { |line| line.start_with?(" ") }].join(" ")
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
    # declare the methods they name, each with the removal version its own message gives; a warning
    # anywhere else is known by its message.
    def record(node)
      namespace = @namespace.join("::")
      named = @method ? [] : declared(Array(node.arguments&.arguments))
      if named.empty?
        texts = strings(node)
        add(@method ? "#{namespace}#{@method}" : "#{namespace}: #{texts.join}", node, texts)
      else
        named.each { |name, value| add("#{namespace}##{name}", node, value ? strings(value) : []) }
      end
    end

    # Joined, since a message split across adjacent literals can split the removal version too.
    def add(id, node, texts)
      @deprecations << Deprecation.new(id:, path: @path, line: node.location.start_line,
                                       horizons: texts.join.scan(REMOVAL_VERSION).flatten)
    end

    # The methods a `deprecate` declaration names, mapped to each one's message or replacement, if given.
    def declared(arguments)
      pairs = arguments.grep(Prism::KeywordHashNode).flat_map(&:elements).grep(Prism::AssocNode)
      keyed = pairs.select { |pair| pair.key.is_a?(Prism::SymbolNode) }.map { |pair| [pair.key.unescaped, pair.value] }
      positional = arguments.grep(Prism::SymbolNode).map { |symbol| [symbol.unescaped, nil] }
      (positional + keyed).to_h.except("deprecator")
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
      if node.name == :new && node.receiver&.slice&.delete_prefix("::") == "ActiveSupport::Deprecation"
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
