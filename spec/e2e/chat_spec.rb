require_relative "e2e_helper"

RSpec.describe "NitroIntelligence::Client#chat", :e2e do
  include_context "with a traced request"

  let(:message) { "Reply with the single word pong and nothing else." }

  it "answers the message and records the completion with its usage and cost" do
    response = client.chat(message:, parameters: { max_tokens: 1000, **trace_parameters })

    expect(response.choices.first.message.content).to match(/pong/i)
    expect(response.last_response.headers["x-litellm-model-group"]).to eq(E2eHelpers::TEXT_MODEL)

    generation = recorded_request("chat-completion")
    expect_request(generation, name: "chat-completion")
    expect(generation["model"]).to eq(response.model)
    expect(CerebroReader.parse(generation["input"])).to eq([{ "role" => "user", "content" => message }])
    expect(CerebroReader.parse(generation["output"])).to include("role" => "assistant",
                                                                 "content" => a_string_matching(/pong/i))
    expect_accounted(generation, response)
  end

  context "without an observability project" do
    subject(:client) { NitroIntelligence::Client.new(inference_timeout: 120) }

    it "answers the message, with the gateway's cost and call ID on the response" do
      response = client.chat(message:, parameters: { max_tokens: 1000, metadata: e2e_metadata })

      expect(response.choices.first.message.content).to match(/pong/i)
      expect(response.usage.total_tokens).to be_positive
      expect(gateway_cost(response)).to be_positive
      expect(response.last_response.headers["x-litellm-call-id"]).to be_present
    end
  end

  context "with a prompt managed in Cerebro" do
    # Production and the "e2e" label are on different versions with different system messages and
    # config, so the version and messages a completion records, and the parameters it was created with,
    # show which one the client used.
    let(:system_messages) do
      { production: "You answer with exactly one word.", e2e: "You answer with a single word." }
    end
    let(:max_tokens) { { production: 1000, e2e: 1200 } }
    let!(:fixture) do
      definitions = system_messages.map do |label, system|
        {
          type: "chat",
          prompt: [
            { role: "system", content: system },
            { role: "user", content: "Reply with the single word {{word}} and nothing else." },
          ],
          config: { max_tokens: max_tokens.fetch(label) },
          labels: [label.to_s],
        }
      end
      cerebro.prompt_fixture("nitro-intelligence.rb e2e", *definitions)
    end
    let(:prompt_name) { fixture.name }
    let(:versions) { system_messages.keys.zip(fixture.versions).to_h }

    def compiled_messages(label)
      [{ "role" => "system", "content" => system_messages.fetch(label) }, { "role" => "user", "content" => message }]
    end

    # Asks for a completion with the parameters given, and checks it against the prompt version the
    # label names.
    def expect_prompted_completion(label:, **parameters)
      response, completions = chat_completions do
        client.chat(parameters: { prompt_variables: { word: "pong" }, **parameters, **trace_parameters })
      end

      expect(response.choices.first.message.content).to match(/pong/i)
      # The version's config reaches the gateway.
      expect(completions).to contain_exactly(include(max_tokens: max_tokens.fetch(label)))
      expect_prompted_generation(response, label:)
    end

    # The completion as Cerebro recorded it, linked to the version the label names.
    def expect_prompted_generation(response, label:)
      version = versions.fetch(label)
      generation = recorded_request("chat-completion")
      expect_request(generation, name: "chat-completion")
      expect(generation).to include("promptName" => prompt_name, "promptVersion" => version)
      expect(CerebroReader.parse(generation["input"])).to eq(compiled_messages(label))
      expect_metadata(generation, prompt_name:, prompt_version: version)
      expect_accounted(generation, response)
    end

    it "compiles the production prompt, applies its config and links the completion to its version" do
      expect_prompted_completion(label: :production, prompt_name:)
    end

    it "uses the prompt at the label asked for" do
      expect_prompted_completion(label: :e2e, prompt_name:, prompt_label: "e2e")
    end

    it "uses the prompt at the version asked for" do
      expect_prompted_completion(label: :e2e, prompt_name:, prompt_version: versions.fetch(:e2e))
    end

    it "falls back to another prompt when the one asked for does not exist" do
      expect_prompted_completion(label: :production, prompt_name: "nitro-intelligence.rb e2e: no such prompt",
                                 prompt_fallback_name: prompt_name)
    end

    it "reads the prompt with its version, labels and config" do
      prompt = client.prompt(prompt_name, label: "e2e")

      expect(prompt).to have_attributes(name: prompt_name, type: "chat", version: versions.fetch(:e2e),
                                        config: { max_tokens: 1200 })
      expect(prompt.labels).to include("e2e")
      expect(prompt.labels).not_to include("production")
      expect(prompt.compile(word: "pong").map(&:deep_stringify_keys)).to eq(compiled_messages(:e2e))
    end
  end

  context "with a project that masks content" do
    it "records the completion's usage and cost but none of its content" do
      response = masked_client.chat(message:, parameters: { max_tokens: 1000, **trace_parameters })

      expect(response.choices.first.message.content).to match(/pong/i)

      generation = recorded_request("chat-completion")
      expect_request(generation, name: "chat-completion")
      expect_masked(generation)
      expect_accounted(generation, response)
    end
  end

  context "when the gateway refuses the request" do
    it "raises, and records the failure" do
      error = nil
      expect do
        client.chat(message:, parameters: { model: E2eHelpers::UNKNOWN_MODEL, **trace_parameters })
      rescue OpenAI::Errors::APIStatusError => e
        error = e
        raise
      end.to raise_error(OpenAI::Errors::APIStatusError)

      generation = recorded_request("chat-completion")
      expect(generation).to include("traceName" => trace_name, "model" => E2eHelpers::UNKNOWN_MODEL,
                                    "level" => "ERROR", "statusMessage" => a_string_starting_with("OpenAI::Errors::"))
      expect(CerebroReader.parse(generation["input"])).to eq([{ "role" => "user", "content" => message }])
      # The gateway sends its call ID on the errors it raises once it has taken the request on, and the
      # failure records whichever it sent.
      expect(generation.fetch("metadata")["litellm_call_id"]).to eq(error.headers["x-litellm-call-id"])
    end
  end
end
