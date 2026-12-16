require "nitro_intelligence/assistants"

module NitroIntelligence
  # One assistant resolved by name: the client for its deployment, plus the id every run has to
  # carry.
  #
  # Credentials are supplied by the host. Where they come from is the host's business -- an
  # environment variable its deployment mounts, a secrets store, a literal in configuration --
  # so nothing here encodes one deployment's wiring.
  #
  # @example
  #   assistant = NitroIntelligence.assistants["candidate-concierge"]
  #   result = assistant.run(thread_id:, messages:)
  class Assistant
    # Raised when an assistant's entry lacks its `api_key` or `assistant_id`, naming each one
    # missing.
    class ConfigurationError < StandardError; end
    class ThreadIdError < ArgumentError; end

    # @api private
    DEFAULT_USER_ID = Assistants::DEFAULT_USER_ID

    # @api private
    # `base_url` is not among them: the client defaults it, so it cannot be missing.
    REQUIRED = %w[api_key assistant_id].freeze

    # @api private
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

    # The calls that identify an assistant take it from here rather than from the caller.
    # Everything else is thread-scoped and delegates untouched.
    #
    # {Assistants#run} for this assistant.
    #
    # @param thread_id [String]
    # @param messages [Array<Hash>]
    # @param kwargs [Hash] the rest of {Assistants#run}'s arguments, except `assistant_id`
    # @return [RunResult]
    # @raise [ArgumentError] when given an `assistant_id`
    # @raise (see Assistants#run)
    def run(messages:, **kwargs)
      reject_assistant_id!(kwargs)
      client.run(assistant_id:, messages:, **with_thread_id!(kwargs))
    end

    # {Assistants#review} for this assistant.
    #
    # @param thread_id [String]
    # @param kwargs [Hash] the rest of {Assistants#review}'s arguments, except `assistant_id`
    # @return [RunResult]
    # @raise [ArgumentError] when given an `assistant_id`
    # @raise (see Assistants#review)
    def review(**kwargs)
      reject_assistant_id!(kwargs)
      client.review(assistant_id:, **with_thread_id!(kwargs))
    end

    # {Assistants#hand_back_escalation} on this assistant's client, with the same arguments.
    #
    # @param thread_id [String]
    # @return [Escalation]
    # @raise (see Assistants#hand_back_escalation)
    def hand_back_escalation(**kwargs)
      client.hand_back_escalation(**with_thread_id!(kwargs))
    end

    # {Assistants#close_escalation} on this assistant's client, with the same arguments.
    #
    # @param thread_id [String]
    # @return [Escalation]
    # @raise (see Assistants#close_escalation)
    def close_escalation(**kwargs)
      client.close_escalation(**with_thread_id!(kwargs))
    end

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

    def seed_from(thread_id)
      prefix = "#{assistant_id}:"
      raise ThreadIdError, "#{thread_id} does not belong to #{assistant_id}" unless thread_id.start_with?(prefix)

      thread_id.delete_prefix(prefix)
    end

    # @!method thread_state(thread_id:)
    #   {Assistants#thread_state}.
    #   @return (see Assistants#thread_state)
    # @!method thread_messages(thread_id:)
    #   {Assistants#thread_messages}.
    #   @return (see Assistants#thread_messages)
    # @!method under_review(thread_id:)
    #   {Assistants#under_review}.
    #   @return (see Assistants#under_review)

    def thread_state(**kwargs)
      client.thread_state(**with_thread_id!(kwargs))
    end

    def thread_messages(**kwargs)
      client.thread_messages(**with_thread_id!(kwargs))
    end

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
