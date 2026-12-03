require "spec_helper"
require "nitro_intelligence/client/observers/langfuse_observer"

RSpec.describe NitroIntelligence::Client::Observers::LangfuseObserver do
  let(:fake_observability_client) { double("ObservabilityClient", observing?: false) }
  let(:mask_content) { false }
  let(:fake_project) do
    double("Project", mask_content?: mask_content).tap do |project|
      allow(project).to receive(:mask) { |value| mask_content && !value.nil? ? "[masked]" : value }
    end
  end
  let(:fake_project_client) do
    double("ProjectClient", observability_client: fake_observability_client, project: fake_project)
  end
  let(:observer) { described_class.new(project_client: fake_project_client) }

  let(:fake_generation) do
    double(
      "Generation",
      update_trace: nil,
      update: nil,
      :model= => nil,
      :model_parameters= => nil,
      :usage_details= => nil,
      :cost_details= => nil,
      :input= => nil,
      :output= => nil,
      :metadata= => nil
    )
  end

  let(:fake_config) do
    double("Configuration", observability_user_id: "global-user-123", current_revision: "rev-v1.0")
  end

  before do
    allow(NitroIntelligence).to receive(:configuration).and_return(fake_config)
    allow(NitroIntelligence).to receive(:environment).and_return(:test)
    allow(Langfuse).to receive(:propagate_attributes).and_yield
    allow(fake_observability_client).to receive(:observe).and_yield(fake_generation)
  end

  describe "#observe" do
    let(:default_args) do
      {
        type: :generation,
        parameters: { model: "gpt-4", metadata: {} },
        trace_name: "test-trace",
      }
    end

    it "wraps execution in Langfuse propagation and observability blocks" do
      expect(Langfuse).to receive(:propagate_attributes).with(
        user_id: "global-user-123",
        metadata: {}
      ).and_yield

      expect(fake_observability_client).to receive(:observe).with(
        "chat-completion",
        as_type: :generation,
        trace_id: nil,
        environment: "test",
        model: "gpt-4",
        metadata: {}
      ).and_yield(fake_generation)

      expect(fake_generation).to receive(:update_trace).with(name: "test-trace")

      result = observer.observe("chat-completion", **default_args) do |generation|
        expect(generation).to eq(fake_generation)
        ["success_result", nil]
      end

      expect(result).to eq("success_result")
    end

    it "passes custom metadata from parameters to Langfuse" do
      custom_metadata = { custom_key: "value", another_key: "another_value" }

      expect(Langfuse).to receive(:propagate_attributes).with(
        user_id: "global-user-123",
        metadata: { custom_key: "value", another_key: "another_value" }
      ).and_yield

      expect(fake_observability_client).to receive(:observe).with(
        "chat-completion",
        as_type: :generation,
        trace_id: nil,
        environment: "test",
        model: "gpt-4",
        metadata: { custom_key: "value", another_key: "another_value" }
      ).and_yield(fake_generation)

      expect(fake_generation).to receive(:update_trace).with(name: "test-trace")

      result = observer.observe(
        "chat-completion",
        **default_args, parameters: { model: "gpt-4", metadata: custom_metadata }
      ) do |_generation|
        ["success_result", nil]
      end

      expect(result).to eq("success_result")
    end

    it "generates a trace_id if trace_seed is provided" do
      allow(NitroIntelligence::Trace).to receive(:create_id).with(seed: "seed-456").and_return("generated-trace-id")

      expect(fake_observability_client).to receive(:observe).with(
        anything,
        hash_including(trace_id: "generated-trace-id")
      ).and_yield(fake_generation)

      observer.observe("chat-completion", **default_args, parameters: { trace_seed: "seed-456", metadata: {} }) do
        ["result", nil]
      end
    end

    context "when a prompt is provided" do
      let(:fake_prompt) { double("Prompt", name: "onboarding-prompt", version: "v2") }

      it "updates metadata and generation with prompt information" do
        expect(Langfuse).to receive(:propagate_attributes).with(
          hash_including(
            metadata: hash_including(
              prompt_name: "onboarding-prompt",
              prompt_version: "v2"
            )
          )
        ).and_yield

        # FIX: Added explicit curly braces to expect a positional hash instead of kwargs
        expect(fake_generation).to receive(:update).with({ prompt: { name: "onboarding-prompt", version: "v2" } })

        observer.observe("chat-completion", **default_args, prompt: fake_prompt) do
          ["result", nil]
        end
      end

      it "names the prompt in the request's metadata without changing the caller's hash" do
        caller_metadata = { ticket: "1" }
        parameters = { model: "gpt-4", metadata: caller_metadata }

        observer.observe("chat-completion", **default_args, parameters:, prompt: fake_prompt) do
          ["result", nil]
        end

        expect(parameters[:metadata]).to eq(ticket: "1", prompt_name: "onboarding-prompt", prompt_version: "v2")
        expect(caller_metadata).to eq(ticket: "1")
      end
    end

    context "when trace attributes are returned from the block" do
      let(:fake_model_catalog) { double("ModelCatalog") }
      let(:fake_model_config) { double("ModelConfig", omit_output_fields: nil) }

      before do
        allow(NitroIntelligence).to receive(:model_catalog).and_return(fake_model_catalog)
        allow(fake_model_catalog).to receive(:lookup_by_name).with("gpt-4", discover: false).and_return(fake_model_config)
      end

      it "records the cost the gateway reported" do
        expect(fake_generation).to receive(:cost_details=).with({ total: 5.85e-06 })

        observer.observe("chat-completion", **default_args) do
          ["result", { model: "gpt-4", usage_details: { total_tokens: 42 }, cost_details: { total: 5.85e-06 } }]
        end
      end

      it "leaves the cost unset when the gateway did not price the request" do
        # Recording a zero here would assert the request was free rather than unpriced.
        expect(fake_generation).not_to receive(:cost_details=)

        observer.observe("chat-completion", **default_args) do
          ["result", { model: "gpt-4", usage_details: { total_tokens: 42 }, cost_details: nil }]
        end
      end

      it "updates generation attributes with trace values" do
        trace_attrs = {
          model: "gpt-4",
          input: "input text",
          output: "output text",
          usage_details: { total_tokens: 42 },
        }

        expect(fake_generation).to receive(:model=).with("gpt-4")
        expect(fake_generation).to receive(:usage_details=).with({ total_tokens: 42 })
        expect(fake_generation).to receive(:input=).with("input text")
        expect(fake_generation).to receive(:output=).with("output text")

        observer.observe("chat-completion", **default_args) do
          ["result", trace_attrs]
        end
      end

      context "when model specifies output fields to omit (truncation)" do
        let(:fake_model_config) do
          double("ModelConfig", omit_output_fields: [%i[data image_base64], [:choices, 0, :heavy_data]])
        end

        it "mutates the output hash by replacing specified nested keys with '[Truncated...]'" do
          original_output = {
            data: { image_base64: "very_long_string", metadata: "keep me" },
            choices: [{ heavy_data: "too_much", ok_data: "fine" }],
          }

          expected_truncated_output = {
            data: { image_base64: "[Truncated...]", metadata: "keep me" },
            choices: [{ heavy_data: "[Truncated...]", ok_data: "fine" }],
          }

          expect(fake_generation).to receive(:output=).with(expected_truncated_output)

          observer.observe("chat-completion", **default_args) do
            ["result", { model: "gpt-4", input: "input text", output: original_output }]
          end
        end

        it "finds the model by the requested name when the response gives a dated one" do
          allow(fake_model_catalog).to receive(:lookup_by_name).with("gpt-4-2024-07-18", discover: false)

          expect(fake_generation).to receive(:output=).with({ data: { image_base64: "[Truncated...]" } })

          observer.observe("chat-completion", **default_args) do
            ["result", { model: "gpt-4-2024-07-18", output: { data: { image_base64: "very_long_string" } } }]
          end
        end
      end

      it "omits the fields of both the requested model and the response's model" do
        dated = double("ModelConfig", omit_output_fields: [%i[provider_specific_fields detail]])
        allow(fake_model_catalog).to receive(:lookup_by_name).with("gpt-4-2024-07-18", discover: false).and_return(dated)

        expect(fake_generation).to receive(:output=).with({ provider_specific_fields: { detail: "[Truncated...]" } })

        observer.observe("chat-completion", **default_args) do
          ["result", { model: "gpt-4-2024-07-18", output: { provider_specific_fields: { detail: "secret" } } }]
        end
      end

      it "skips an omitted path that a plain-text output cannot contain" do
        allow(fake_model_config).to receive(:omit_output_fields).and_return([%i[provider_specific_fields detail], [:text]])

        expect(fake_generation).to receive(:output=).with("the transcript")

        result = observer.observe("transcription", **default_args) { ["result", { output: "the transcript" }] }
        expect(result).to eq("result")
      end

      it "never asks the gateway for a model while recording a response" do
        gateway_models = instance_double(NitroIntelligence::GatewayModels)
        allow(gateway_models).to receive(:fetch)
        catalog = NitroIntelligence::ModelCatalog.new({ models: [{ name: "gpt-4", type: "text" }] }, gateway_models)
        allow(NitroIntelligence).to receive(:model_catalog).and_return(catalog)

        observer.observe("chat-completion", **default_args, parameters: { model: "gpt-4o-mini", metadata: {} }) do
          ["result", { model: "gpt-4o-mini-2024-07-18", output: "output text" }]
        end

        expect(gateway_models).not_to have_received(:fetch)
      end
    end

    describe "recording what a handler reported off the response" do
      before do
        catalog = double("ModelCatalog")
        allow(catalog).to receive(:lookup_by_name).and_return(double("ModelConfig", omit_output_fields: nil))
        allow(NitroIntelligence).to receive(:model_catalog).and_return(catalog)
      end

      def observe_returning(trace_attributes)
        allow(fake_observability_client).to receive(:observe).and_yield(fake_generation)
        observer.observe("op", type: :generation, parameters: { metadata: {} }, trace_name: "t") do |_gen|
          [:result, trace_attributes]
        end
      end

      it "writes the settings a generation ran under" do
        parameters = { temperature: 0.3, top_p: 0.9 }
        expect(fake_generation).to receive(:model_parameters=).with(parameters)

        observe_returning(model_parameters: parameters)
      end

      it "leaves an attribute alone when the handler reported none" do
        # Absence has to mean absence: a handler that cannot know a value is not asserting one.
        expect(fake_generation).not_to receive(:model_parameters=)

        observe_returning(model: "a-model")
      end

      it "records a generation the endpoint answered but did not finish, as a warning" do
        # Neither a success worth saying nothing about nor a failure the request raised on.
        expect(fake_generation).to receive(:update).with(
          level: "WARNING", status_message: "incomplete: max_output_tokens"
        )

        observe_returning(status_message: "incomplete: max_output_tokens")
      end

      it "lets a handler choose the level it is recorded at" do
        expect(fake_generation).to receive(:update).with(
          level: "DEBUG", status_message: "cancelled"
        )

        observe_returning(level: "DEBUG", status_message: "cancelled")
      end

      it "says nothing about status when the handler reported none" do
        expect(fake_generation).not_to receive(:update)

        observe_returning(model: "a-model")
      end

      it "truncates a status message too long to record" do
        expect(fake_generation).to receive(:update) do |attrs|
          expect(attrs[:status_message].length).to eq(described_class::MAX_STATUS_MESSAGE_LENGTH)
        end

        observe_returning(status_message: "x" * (described_class::MAX_STATUS_MESSAGE_LENGTH + 100))
      end
    end

    describe "recording the input before the request runs" do
      it "records input on the observation up front, which the trace takes from its root observation" do
        expect(fake_generation).to receive(:input=).with([{ role: "user", content: "hi" }])
        expect(fake_generation).not_to receive(:update_trace).with(hash_including(:input))

        observer.observe("chat-completion", **default_args, input: [{ role: "user", content: "hi" }]) do
          ["result", nil]
        end
      end

      it "records nothing when the handler supplies no input" do
        expect(fake_generation).not_to receive(:input=)

        observer.observe("chat-completion", **default_args) { ["result", nil] }
      end
    end

    describe "when the request raises" do
      let(:error) { StandardError.new("boom") }

      it "re-raises so callers still see the failure" do
        expect { observer.observe("chat-completion", **default_args) { raise error } }
          .to raise_error(error)
      end

      it "marks the observation as an error with the exception detail" do
        expect(fake_generation).to receive(:update).with(
          level: "ERROR",
          status_message: "StandardError: boom"
        )

        suppress_error { observer.observe("chat-completion", **default_args) { raise error } }
      end

      it "truncates a status message that would bloat the observation" do
        expect(fake_generation).to receive(:update) do |attrs|
          expect(attrs[:status_message].length).to eq(described_class::MAX_STATUS_MESSAGE_LENGTH)
        end

        suppress_error do
          observer.observe("chat-completion", **default_args) { raise StandardError, "x" * 5000 }
        end
      end

      it "records the gateway call ID from the error response headers" do
        api_error = StandardError.new("bad request")
        allow(api_error).to receive(:headers).and_return("x-litellm-call-id" => "call-abc-123")

        expect(fake_generation).to receive(:metadata=).with({ litellm_call_id: "call-abc-123" })

        suppress_error { observer.observe("chat-completion", **default_args) { raise api_error } }
      end

      # `generation.metadata =` reads like a replacement, and the failure path would be
      # broken if it were one: an error carrying x-litellm-call-id would drop the
      # rails_request_id and job_id that make the observation findable from the logs.
      # It is not a replacement - langfuse-rb flattens each key into its own OTel span
      # attribute - but that is a guarantee of the SDK rather than of this code, so it
      # is pinned here.
      it "adds the call ID alongside existing metadata rather than replacing it" do
        existing = Langfuse::OtelAttributes.create_observation_attributes(
          "generation", { metadata: { rails_request_id: "req-1", job_id: "job-1" } }
        )
        added = Langfuse::OtelAttributes.create_observation_attributes(
          "generation", { metadata: { litellm_call_id: "call-abc-123" } }
        )

        metadata_keys = ->(attributes) { attributes.keys.grep(/\Alangfuse\.observation\.metadata\./) }

        expect(metadata_keys.call(added)).to eq(["langfuse.observation.metadata.litellm_call_id"])
        expect(metadata_keys.call(existing) & metadata_keys.call(added)).to be_empty
      end

      it "records no call ID when the error carries no response headers" do
        expect(fake_generation).not_to receive(:metadata=)

        suppress_error { observer.observe("chat-completion", **default_args) { raise error } }
      end

      it "still records the input that was sent" do
        expect(fake_generation).to receive(:input=).with("the prompt")

        suppress_error do
          observer.observe("chat-completion", **default_args, input: "the prompt") { raise error }
        end
      end
    end

    describe "when the project masks content" do
      let(:mask_content) { true }
      let(:fake_model_config) { double("ModelConfig", omit_output_fields: [%i[data image_base64]]) }

      before do
        fake_model_catalog = double("ModelCatalog", lookup_by_name: fake_model_config)
        allow(NitroIntelligence).to receive(:model_catalog).and_return(fake_model_catalog)
      end

      it "records the input up front as masked" do
        expect(fake_generation).to receive(:input=).with("[masked]")

        observer.observe("chat-completion", **default_args, input: [{ role: "user", content: "hi" }]) do
          ["result", nil]
        end
      end

      it "masks the whole output however the provider shaped it" do
        output = { content: "hello", reasoning_content: "thinking", provider_specific_fields: { reasoning: "thinking" } }

        expect(fake_generation).to receive(:output=).with("[masked]")

        observer.observe("chat-completion", **default_args) do
          ["result", { model: "gpt-4", output: }]
        end
      end

      it "masks an input that only the response step reports" do
        expect(fake_generation).to receive(:input=).with("[masked]")

        observer.observe("chat-completion", **default_args) do
          ["result", { model: "gpt-4", input: [{ role: "user", content: "hi" }], output: "hello" }]
        end
      end

      it "still records what the request cost and how it ran" do
        expect(fake_generation).to receive(:model=).with("gpt-4")
        expect(fake_generation).to receive(:usage_details=).with({ total_tokens: 42 })
        expect(fake_generation).to receive(:cost_details=).with({ total: 5.85e-06 })

        observer.observe("chat-completion", **default_args) do
          ["result", { model: "gpt-4", output: "hello", usage_details: { total_tokens: 42 }, cost_details: { total: 5.85e-06 } }]
        end
      end

      it "does not truncate an output it does not record" do
        expect do
          observer.observe("chat-completion", **default_args) do
            ["result", { model: "gpt-4", output: { data: { image_base64: "long" } } }]
          end
        end.not_to raise_error
      end

      it "records which error occurred without what it said" do
        expect(fake_generation).to receive(:update).with(level: "ERROR", status_message: "StandardError")

        suppress_error do
          observer.observe("chat-completion", **default_args) { raise StandardError, "the prompt said: secret" }
        end
      end

      it "still records the gateway call ID of a failure" do
        api_error = StandardError.new("bad request")
        allow(api_error).to receive(:headers).and_return("x-litellm-call-id" => "call-abc-123")

        expect(fake_generation).to receive(:metadata=).with({ litellm_call_id: "call-abc-123" })

        suppress_error { observer.observe("chat-completion", **default_args) { raise api_error } }
      end

      it "leaves caller metadata alone" do
        expect(fake_observability_client).to receive(:observe).with(
          "chat-completion", hash_including(metadata: { job_id: "job-1" })
        ).and_yield(fake_generation)

        observer.observe(
          "chat-completion", **default_args, parameters: { model: "gpt-4", metadata: { job_id: "job-1" } }
        ) { ["result", nil] }
      end
    end

    describe "session and tag propagation" do
      it "forwards session_id and tags when the caller sets them" do
        expect(Langfuse).to receive(:propagate_attributes).with(
          user_id: "global-user-123",
          metadata: {},
          session_id: "deploy-42",
          tags: ["deployment-failure-analyzer"]
        ).and_yield

        observer.observe(
          "chat-completion",
          **default_args,
          parameters: { model: "gpt-4", metadata: {}, session_id: "deploy-42",
                        tags: ["deployment-failure-analyzer"] }
        ) { ["result", nil] }
      end

      it "omits them entirely when the caller sets neither" do
        expect(Langfuse).to receive(:propagate_attributes).with(
          user_id: "global-user-123",
          metadata: {}
        ).and_yield

        observer.observe("chat-completion", **default_args) { ["result", nil] }
      end

      it "prefers a caller-supplied user_id over the global one" do
        expect(Langfuse).to receive(:propagate_attributes).with(
          hash_including(user_id: "caller-user")
        ).and_yield

        observer.observe(
          "chat-completion",
          **default_args,
          parameters: { model: "gpt-4", metadata: {}, user_id: "caller-user" }
        ) { ["result", nil] }
      end
    end
  end

  def suppress_error
    yield
  rescue
    nil
  end
end
