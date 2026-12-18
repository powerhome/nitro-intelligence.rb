require "nitro_intelligence/assistants"

module NitroIntelligence
  # One assistant resolved by name: the client for its deployment, plus the id every run has to
  # carry.
  #
  # Credentials are supplied by the host. Where they come from is the host's business -- an
  # environment variable its deployment mounts, a secrets store, a literal in configuration --
  # so nothing here encodes one deployment's wiring.
  #
  # Every thread-scoped call takes exactly one of `thread_id:` or `thread_id_seed:`. A
  # `thread_id:` is used as given. A `thread_id_seed:` -- whatever identifies the conversation
  # in the host's own records, such as a record id -- is built into a thread id that carries
  # this assistant's id, `"#{assistant_id}:#{seed}"`, so the same seed never names the same
  # thread for two assistants or two environments. See {#thread_id_for}.
  #
  # @example
  #   assistant = NitroIntelligence.assistants["candidate-concierge"]
  #   result = assistant.run(thread_id_seed: application.id, messages:)
  class Assistant
    # Raised when an assistant's entry lacks its `api_key` or `assistant_id`, naming each one
    # missing.
    class ConfigurationError < StandardError; end
    # Raised when a seed cannot be built into a thread id, and when a thread id does not belong
    # to this assistant. An ArgumentError, since either way the caller passed something unusable.
    class ThreadIdError < ArgumentError; end

    # @api private
    DEFAULT_USER_ID = Assistants::DEFAULT_USER_ID

    # @api private
    # `base_url` is not among them: the client defaults it, so it cannot be missing.
    REQUIRED = %w[api_key assistant_id].freeze

    # @api private
    # Cerebro drops a session id longer than this without an error, and the session id is the
    # thread id, so a longer one is refused where it is built instead.
    MAX_THREAD_ID_LENGTH = 200

    # The key an assistant is filed and looked up under. Not its name: an entry usually carries
    # a `name` of its own, a human-readable label for the assistant's record, and the two are
    # different things.
    #
    # @return [String]
    attr_reader :key

    # @return [String] the assistant's id in Assistants
    attr_reader :assistant_id
    # @return [String] the Assistants deployment that serves it
    attr_reader :base_url
    # @return [String] the user its threads are created for
    attr_reader :user_id

    # Whether a `thread_id_seed:` falls back to a thread under the bare seed, for conversations
    # started before thread ids carried the assistant id. When on, each such call first looks up
    # the prefixed thread, then the bare one, and uses the bare one only if it alone exists. A
    # brand new conversation gets the prefixed id; nothing is created by the lookup.
    #
    # Meant to be turned on per assistant while its old threads finish, then off. Only `true`
    # turns it on.
    #
    # @return [Boolean]
    attr_reader :legacy_thread_ids

    # The key is positional so that splatting an entry cannot overwrite it, whatever the entry
    # happens to carry.
    #
    # Extra keys are accepted and ignored for the same reason: an entry carries fields the
    # application has no use for, such as the graph or the observability project it reports to.
    #
    # @api private
    def initialize(key, base_url: nil, api_key: nil, assistant_id: nil, user_id: nil, legacy_thread_ids: false,
                   **_kwargs) # rubocop:disable Metrics/ParameterLists
      @key = key.to_s
      @base_url = base_url.presence || Assistants::DEFAULT_BASE_URL
      @api_key = api_key.presence
      @assistant_id = assistant_id.presence
      @user_id = user_id.presence || DEFAULT_USER_ID
      @legacy_thread_ids = legacy_thread_ids == true

      validate!
    end

    # The client the assistant's calls go through, for anything this class does not expose.
    #
    # @return [Assistants]
    def client
      @client ||= Assistants.new(base_url: @base_url, api_key: @api_key, user_id: @user_id)
    end

    # The calls that identify an assistant take it from here rather than from the caller. Every
    # call resolves its thread id the same way, then delegates the rest untouched.
    #
    # {Assistants#run} for this assistant.
    #
    # @param messages [Array<Hash>]
    # @param kwargs [Hash] `thread_id:` or `thread_id_seed:`, and the rest of {Assistants#run}'s
    #   arguments, except `assistant_id`
    # @option kwargs [String] :thread_id the thread, used as given
    # @option kwargs [#to_s] :thread_id_seed what the thread is built from; see {#thread_id_for}
    # @return [RunResult]
    # @raise [ArgumentError] when given an `assistant_id`, or when not given exactly one of
    #   `thread_id` or `thread_id_seed`
    # @raise [ThreadIdError] when the seed cannot be built into a thread id
    # @raise (see Assistants#run)
    def run(messages:, **kwargs)
      reject_assistant_id!(kwargs)
      client.run(assistant_id:, messages:, **with_thread_id!(kwargs))
    end

    # {Assistants#review} for this assistant.
    #
    # @param kwargs [Hash] `thread_id:` or `thread_id_seed:`, and the rest of
    #   {Assistants#review}'s arguments, except `assistant_id`
    # @option (see #run)
    # @return [RunResult]
    # @raise (see #run)
    # @raise (see Assistants#review)
    def review(**kwargs)
      reject_assistant_id!(kwargs)
      client.review(assistant_id:, **with_thread_id!(kwargs))
    end

    # {Assistants#hand_back_escalation} on this assistant's client, with the same arguments.
    #
    # @param kwargs [Hash] `thread_id:` or `thread_id_seed:`, and the rest of
    #   {Assistants#hand_back_escalation}'s arguments
    # @option (see #run)
    # @return [Escalation]
    # @raise (see #thread_state)
    # @raise (see Assistants#hand_back_escalation)
    def hand_back_escalation(**kwargs)
      client.hand_back_escalation(**with_thread_id!(kwargs))
    end

    # {Assistants#close_escalation} on this assistant's client, with the same arguments.
    #
    # @param kwargs [Hash] `thread_id:` or `thread_id_seed:`, and the rest of
    #   {Assistants#close_escalation}'s arguments
    # @option (see #run)
    # @return [Escalation]
    # @raise (see #thread_state)
    # @raise (see Assistants#close_escalation)
    def close_escalation(**kwargs)
      client.close_escalation(**with_thread_id!(kwargs))
    end

    # The thread id this assistant uses for `seed`: `"#{assistant_id}:#{seed}"`. The same seed
    # always gives the same id, and a different one for every other assistant, so it needs no
    # storage or lookup. Use it for anything outside this class's own calls, such as calling the
    # Assistants API directly or linking to a Cerebro session.
    #
    # The seed ends up in request paths and in Cerebro, so it must be non-empty, contain no `/`,
    # and leave the whole id ASCII and at most 200 characters. Use record ids, not customer data.
    #
    # @example
    #   assistant.thread_id_for(4561857)
    #   # => "shared-nitro-web-production-confirmation-concierge-05f57358ac34:4561857"
    #
    # @param seed [#to_s] what identifies the conversation in the host's own records
    # @return [String]
    # @raise [ThreadIdError] when the seed is blank, contains `/`, is not ASCII, or makes the id
    #   longer than 200 characters
    def thread_id_for(seed)
      seed = seed.to_s
      raise ThreadIdError, "seed is required" if seed.empty?
      raise ThreadIdError, "seed cannot contain '/'" if seed.include?("/")

      thread_id = "#{assistant_id}:#{seed}"
      raise ThreadIdError, "seed must be ASCII" unless thread_id.ascii_only?
      if thread_id.length > MAX_THREAD_ID_LENGTH
        raise ThreadIdError,
              "thread ID is over #{MAX_THREAD_ID_LENGTH} characters"
      end

      thread_id
    end

    # The seed a thread id from {#thread_id_for} was built from, so a tool handed a thread id can
    # recover the record it names without a lookup.
    #
    # Only ids carrying this assistant's id are accepted, except that while {#legacy_thread_ids}
    # is on, a bare id -- from a thread started before the switch, and so with no `:` -- is
    # returned unchanged. An id carrying another assistant's id is always refused.
    #
    # @example
    #   assistant.seed_from("shared-nitro-web-production-confirmation-concierge-05f57358ac34:4561857")
    #   # => "4561857"
    #
    # @example A thread started before the switch, while legacy_thread_ids is on
    #   assistant.seed_from("4561857") # => "4561857"
    #
    # @param thread_id [String]
    # @return [String]
    # @raise [ThreadIdError] when the id carries another assistant's id, or is bare while
    #   {#legacy_thread_ids} is off, rather than hand back a seed from another assistant's records
    def seed_from(thread_id)
      prefix = "#{assistant_id}:"
      thread_id = thread_id.to_s
      return thread_id.delete_prefix(prefix) if thread_id.start_with?(prefix)
      return thread_id if legacy_thread_ids && !thread_id.include?(":")

      raise ThreadIdError, "#{thread_id} does not belong to #{assistant_id}"
    end

    # {Assistants#thread_state} on this assistant's client.
    #
    # @param kwargs [Hash] `thread_id:` or `thread_id_seed:`
    # @option (see #run)
    # @return (see Assistants#thread_state)
    # @raise [ArgumentError] when given both or neither of `thread_id:` and `thread_id_seed:`
    # @raise [ThreadIdError] when the seed cannot be built into a thread id
    # @raise (see Assistants#thread_state)
    def thread_state(**kwargs)
      client.thread_state(**with_thread_id!(kwargs))
    end

    # {Assistants#thread_messages} on this assistant's client.
    #
    # @param (see #thread_state)
    # @option (see #run)
    # @return (see Assistants#thread_messages)
    # @raise (see #thread_state)
    def thread_messages(**kwargs)
      client.thread_messages(**with_thread_id!(kwargs))
    end

    # {Assistants#under_review} on this assistant's client.
    #
    # @param (see #thread_state)
    # @option (see #run)
    # @return (see Assistants#under_review)
    # @raise (see #thread_state)
    def under_review(**kwargs)
      client.under_review(**with_thread_id!(kwargs))
    end

  private

    # An assistant supplies its own id, so a caller has no business passing one. It would land
    # in the trailing splat, which Ruby applies last, and quietly replace the configured id --
    # routing the call to a different assistant with nothing to show for it. Refuse instead.
    def reject_assistant_id!(kwargs)
      return unless kwargs.key?(:assistant_id)

      raise ArgumentError,
            "assistant #{@key.inspect} supplies its own assistant_id; remove it from the call"
    end

    # Takes `thread_id:` and `thread_id_seed:` out of `kwargs` and returns the thread id to use.
    # A seed is built with #thread_id_for; with legacy_thread_ids on, a thread that exists only
    # under the bare seed is used instead. The lookups only read, so a call that does not create
    # threads still finds a new conversation missing.
    def resolve_thread_id!(kwargs)
      id = kwargs.delete(:thread_id).presence
      seed = kwargs.delete(:thread_id_seed).presence
      raise ArgumentError, "pass thread_id: or thread_id_seed:, not both" if id && seed
      raise ArgumentError, "thread_id: or thread_id_seed: is required" unless id || seed

      return id if id.present?

      prefixed = thread_id_for(seed)
      return prefixed unless legacy_thread_ids
      return prefixed if client.thread_exists?(thread_id: prefixed)

      bare = seed.to_s
      client.thread_exists?(thread_id: bare) ? bare : prefixed
    end

    # `kwargs` as the client takes them: the resolved `thread_id:` in place of whichever of
    # `thread_id:` and `thread_id_seed:` the caller passed. Changes `kwargs`, hence the bang.
    def with_thread_id!(kwargs)
      kwargs.merge(thread_id: resolve_thread_id!(kwargs))
    end

    # Reported together and named, since a host resolving these from somewhere else needs to
    # know which one it failed to supply.
    def validate!
      values = { "api_key" => @api_key, "assistant_id" => @assistant_id }
      missing = REQUIRED.select { |field| values[field].blank? }
      return if missing.empty?

      raise ConfigurationError, "assistant #{@key.inspect} is missing #{missing.join(', ')}"
    end
  end
end
