require "active_support/deprecation"
require "nitro_intelligence/deprecator"

module NitroIntelligence
  # Subclassing Assistants is not supported. What a subclass was documented to rely on -- four
  # private methods and DEFAULT_USER_ID -- stays part of the public API until the next major
  # release, which makes the methods plain private ones and removes the rest, with this file.
  #
  # Assistants reads threads through the four methods, so a subclass overriding one still changes
  # how {#review}, {#under_review} and {#thread_state} behave. A subclass hears of the deprecation
  # when it defines one of them, and when its own code calls one. Assistants' own calls never warn.
  class Assistants
    include ActiveSupport::Deprecation::DeprecatedConstantAccessor

    # @!parse
    #   # The user threads are created for when a client is given none.
    #   #
    #   # @deprecated Only a subclass had use for it, and subclassing Assistants is not supported.
    #   #   Pass `user_id:` to {#initialize} to choose the user. Removed in the next major release.
    #   DEFAULT_USER_ID = "default-user"
    deprecate_constant :DEFAULT_USER_ID, "NitroIntelligence::Assistants::DEFAULT_USER",
                       message: "NitroIntelligence::Assistants::DEFAULT_USER_ID is deprecated and is removed in " \
                                "#{NitroIntelligence.deprecator.deprecation_horizon}; subclassing Assistants " \
                                "is not supported, and a client given no user_id: chooses its own",
                       deprecator: NitroIntelligence.deprecator

    # @api private
    SUBCLASSING_HOOKS = %i[get_thread interrupted? get_thread_state resume_run].freeze

    # @api private
    # Where this gem's own calls to the hooks come from.
    GEM_SOURCE = File.expand_path("..", __dir__)

    # @api private
    # Warns a subclass that overrides one of the hooks.
    def self.method_added(name)
      super
      return if equal?(Assistants) || !SUBCLASSING_HOOKS.include?(name)

      NitroIntelligence.deprecator.warn(
        "#{self.name || 'A subclass of NitroIntelligence::Assistants'} overrides ##{name}, which is " \
        "deprecated and is removed in #{NitroIntelligence.deprecator.deprecation_horizon}; subclassing " \
        "Assistants is not supported, so use its public methods instead"
      )
    end

  private

    # Reads a thread.
    #
    # @!visibility protected
    # @deprecated Subclassing Assistants is not supported. Use the public methods, such as
    #   {#under_review}, instead. Removed in the next major release.
    # @param thread_id [String]
    # @return [Hash] the `GET /threads/{id}` response
    # @raise [ThreadResumptionError] when the thread cannot be read. The message is the response body.
    def get_thread(thread_id:)
      warn_subclassing_hook(:get_thread, caller_locations(1, 1).first)
      parse!(get(path: "/threads/#{thread_id}"), ThreadResumptionError)
    end

    # Whether a thread, as {#get_thread} reads it, is paused.
    #
    # @!visibility protected
    # @deprecated Subclassing Assistants is not supported. Use the public methods, such as
    #   {#under_review}, instead. Removed in the next major release.
    # @param thread [Hash]
    # @return [Boolean]
    def interrupted?(thread)
      warn_subclassing_hook(:interrupted?, caller_locations(1, 1).first)
      thread["status"] == "interrupted"
    end

    # Reads a thread's state.
    #
    # The review flows have always raised ThreadResumptionError when a state read fails, and consumers
    # rescue it as such. A plain read resumes nothing, so #thread_state asks for ThreadStateError.
    #
    # @!visibility protected
    # @deprecated Subclassing Assistants is not supported. Use {#thread_state} instead. Removed in
    #   the next major release.
    # @param thread_id [String]
    # @param error [Class<StandardError>] what to raise when the state cannot be read
    # @return [Hash] the `GET /threads/{id}/state` response
    # @raise [StandardError] `error`, with the response body as its message
    def get_thread_state(thread_id:, error: ThreadResumptionError)
      warn_subclassing_hook(:get_thread_state, caller_locations(1, 1).first)
      parse!(get(path: "/threads/#{thread_id}/state"), error)
    end

    # Resumes a paused thread with `resume` as its `command.resume`, sent as given, and waits for the
    # run.
    #
    # @!visibility protected
    # @deprecated Subclassing Assistants is not supported. Use {#review} instead. Removed in the next
    #   major release.
    # @param thread_id [String]
    # @param assistant_id [String]
    # @param resume [Hash, Array] the `command.resume`
    # @param context [Hash]
    # @return [Hash] the `/runs/wait` response
    # @raise [ThreadResumptionError] when Assistants refuses the resume, with the response body as its
    #   message, or the resumed run fails
    def resume_run(thread_id:, assistant_id:, resume:, context:)
      warn_subclassing_hook(:resume_run, caller_locations(1, 1).first)
      wait_for_run(thread_id:, body: { assistant_id:, command: { resume: }, context: }, error: ThreadResumptionError)
        .first
    end

    def warn_subclassing_hook(name, caller)
      return if caller&.absolute_path&.start_with?("#{GEM_SOURCE}/")

      NitroIntelligence.deprecator.warn(
        "NitroIntelligence::Assistants##{name} is deprecated and is removed in " \
        "#{NitroIntelligence.deprecator.deprecation_horizon}; subclassing Assistants is not supported, " \
        "so use its public methods instead"
      )
    end
  end
end
