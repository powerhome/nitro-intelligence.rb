module NitroIntelligence
  module Client
    # @api private
    module Observers
      # @api private
      class LangfuseObserver
        # The inference gateway returns its own request identifier on every
        # response, including error responses. Recording it on the observation is
        # the only way to line a failed generation up with the gateway's logs.
        # See https://docs.litellm.ai/docs/proxy/response_headers
        LITELLM_CALL_ID_HEADER = "x-litellm-call-id".freeze

        MAX_STATUS_MESSAGE_LENGTH = 2000

        # Attributes a handler may report off a response, each written only when it supplied
        # one. See #record_result for why absence is left as absence.
        RECORDED_ATTRIBUTES = %i[model model_parameters usage_details cost_details input output].freeze

        attr_reader :project_client

        def initialize(project_client:)
          @project_client = project_client
        end

        def observe(operation_name, type:, parameters:, trace_name:, prompt: nil, input: nil, &)
          metadata = parameters[:metadata]
          seed = parameters[:trace_seed]
          trace_id = NitroIntelligence::Trace.create_id(seed:) if seed.present?

          # Into the request's own parameters, so the gateway's spend metadata names the prompt too,
          # without writing into a metadata hash the caller may pass again.
          if prompt
            metadata = parameters[:metadata] = metadata.merge(prompt_name: prompt.name, prompt_version: prompt.version)
          end

          metadata = metadata.transform_values(&:to_s)
          # Inside a trace the application opened, the trace's name, input, output, user, session and
          # tags are the application's, so the request records only its own observation.
          nested = trace_id.nil? && @project_client.observability_client.observing?
          request = { operation_name:, type:, trace_id:, trace_name:, prompt:, input:, metadata:, nested: }
          request[:model] = parameters[:model]

          # Propagating sets the attributes on the active span too, which inside an application's
          # trace is the application's own observation.
          return record_request(**request, &) if nested

          propagated = propagated_attributes(parameters, metadata)
          LangfuseExtension.in_new_trace do
            Langfuse.propagate_attributes(**propagated) { record_request(**request, &) }
          end
        end

      private

        def project
          @project_client.project
        end

        def record_request(operation_name:, type:, trace_id:, trace_name:, prompt:, input:, model:, metadata:, nested:) # rubocop:disable Metrics/ParameterLists
          @project_client.observability_client.observe(
            operation_name, as_type: type, trace_id:, environment: NitroIntelligence.environment.to_s, model:, metadata:
          ) do |generation|
            generation.update_trace(name: trace_name) unless nested
            generation.update({ prompt: { name: prompt.name, version: prompt.version } }) if prompt
            record_input(generation, input)

            result, trace_attributes = observe_failures(generation) { yield(generation) }
            record_result(generation, trace_attributes, requested_model: model)

            result
          end
        end

        # Applied once the response is in hand, so the observation reflects what came
        # back rather than what was asked for. Each attribute is set only when the
        # handler supplied it: an observation that records nothing is better than one
        # asserting a value the response never carried. Cost is the clearest case -
        # the gateway omits the header entirely for a deployment it has no price for,
        # and writing a zero there would read as a free request rather than an
        # unpriced one.
        def record_result(generation, trace_attributes, requested_model: nil)
          return unless trace_attributes

          trace_attributes = masked(trace_attributes)

          # Truncation trims fields out of an output that a masked project does not record.
          unless project.mask_content?
            handle_truncation(trace_attributes[:output], requested_model, trace_attributes[:model])
          end

          RECORDED_ATTRIBUTES.each do |name|
            value = trace_attributes[name]
            record_attribute(generation, name, value) if value
          end

          record_status(generation, trace_attributes)
        end

        # langfuse-rb's embedding observation takes its cost only through #update: unlike a
        # generation, it has no setter for it.
        def record_attribute(observation, name, value)
          setter = :"#{name}="
          if observation.respond_to?(setter)
            observation.public_send(setter, value)
          else
            observation.update(name => value)
          end
        end

        def masked(trace_attributes)
          return trace_attributes unless project.mask_content?

          trace_attributes.merge(
            input: project.mask(trace_attributes[:input]),
            output: project.mask(trace_attributes[:output])
          )
        end

        # A response the endpoint answered but did not finish -- a generation cut off at its
        # token ceiling, say -- is neither a success worth nothing being said about nor a
        # failure the request raised on. Recording it at WARNING leaves it findable without
        # putting it among the errors.
        def record_status(generation, trace_attributes)
          status_message = trace_attributes[:status_message]
          return if status_message.blank?

          generation.update(
            level: trace_attributes[:level] || "WARNING",
            status_message: status_message.truncate(MAX_STATUS_MESSAGE_LENGTH)
          )
        end

        # Recorded before the request is made so that a request which raises still
        # shows what was sent. Handlers whose input is not safe to record twice
        # (image generation sends base64 payloads that are replaced with media
        # references on success) pass no input and rely on the failure record alone.
        def record_input(generation, input)
          return if input.blank?

          generation.input = project.mask(input)
        end

        # `session_id` and `tags` are only forwarded when set so that callers who
        # pass neither keep the existing propagation payload.
        def propagated_attributes(parameters, metadata)
          attributes = {
            user_id: parameters[:user_id] || NitroIntelligence.configuration.observability_user_id,
            metadata:,
          }
          attributes[:session_id] = parameters[:session_id] if parameters[:session_id].present?
          attributes[:tags] = parameters[:tags] if parameters[:tags].present?
          attributes
        end

        # Without this, a request that raises leaves an observation carrying only
        # its name and model - no input, no output, no indication anything went
        # wrong - because langfuse-rb ends the span in an `ensure` and never
        # records the exception.
        def observe_failures(generation)
          yield
        rescue => e
          record_failure(generation, e)
          raise
        end

        def record_failure(generation, error)
          generation.update(level: "ERROR", status_message: failure_message(error))

          call_id = litellm_call_id(error)
          generation.metadata = { litellm_call_id: call_id } if call_id
        end

        # The message of a gateway error can quote the request or the response, so a
        # masked project records which error occurred and nothing it said.
        def failure_message(error)
          return error.class.to_s if project.mask_content?

          "#{error.class}: #{error.message}".truncate(MAX_STATUS_MESSAGE_LENGTH)
        end

        def litellm_call_id(error)
          return nil unless error.respond_to?(:headers)

          error.headers&.[](LITELLM_CALL_ID_HEADER)
        end

        # Omits the fields of both the model the request named, which the catalog already resolved
        # before sending it, and the model the response names, which a provider may give in a dated
        # form with fields of its own. Neither lookup asks the gateway, so recording a response never
        # blocks or fails on it. A path the output cannot contain, such as any path into a
        # transcript's plain text, is skipped.
        def handle_truncation(output, *model_names)
          catalog = NitroIntelligence.model_catalog
          omit_output_fields = model_names.compact.uniq.flat_map do |name|
            catalog.lookup_by_name(name, discover: false)&.omit_output_fields || []
          end

          omit_output_fields.uniq.each do |omit_output_field|
            parent = omit_output_field[0...-1].reduce(output) { |node, key| child(node, key) }
            last_key = omit_output_field.last
            parent[last_key] = "[Truncated...]" if parent.is_a?(Hash) && parent.key?(last_key)
          end
        end

        def child(node, key)
          case node
          when Hash then node[key]
          when Array then node[key] if key.is_a?(Integer)
          end
        end
      end
    end
  end
end
