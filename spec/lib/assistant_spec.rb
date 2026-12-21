require "spec_helper"
require "nitro_intelligence/assistant"

RSpec.describe NitroIntelligence::Assistant do
  subject(:assistant) { described_class.new(key, **attributes) }

  let(:key) { "candidate-concierge" }

  let(:attributes) do
    {
      base_url: "https://nip.example.com",
      api_key: "key-cc",
      assistant_id: "id-cc",
    }
  end

  describe "#initialize" do
    it "exposes what the host supplied" do
      expect(assistant.key).to eq("candidate-concierge")
      expect(assistant.assistant_id).to eq("id-cc")
      expect(assistant.base_url).to eq("https://nip.example.com")
    end

    it "defaults the user id" do
      expect(assistant.user_id).to eq(described_class::DEFAULT_USER_ID)
    end

    context "when no base url is supplied" do
      let(:attributes) { super().except(:base_url) }

      it "defaults to the shared Assistants deployment" do
        expect(assistant.base_url).to eq(NitroIntelligence::Assistants::DEFAULT_BASE_URL)
        expect(assistant.client.base_url).to eq(NitroIntelligence::Assistants::DEFAULT_BASE_URL)
      end
    end

    context "when a blank base url is supplied" do
      let(:attributes) { super().merge(base_url: "  ") }

      it "is treated as absent rather than as a validation failure" do
        expect(assistant.base_url).to eq(NitroIntelligence::Assistants::DEFAULT_BASE_URL)
      end
    end

    context "when a user id is supplied" do
      let(:attributes) { super().merge(user_id: "nitro-web") }

      it "uses it" do
        expect(assistant.user_id).to eq("nitro-web")
      end
    end

    describe "validation" do
      it "names every missing credential at once" do
        expect { described_class.new("candidate-concierge") }
          .to raise_error(described_class::ConfigurationError,
                          /"candidate-concierge" is missing api_key, assistant_id/)
      end

      it "names only what is missing" do
        expect { described_class.new(key, **attributes.except(:assistant_id)) }
          .to raise_error(described_class::ConfigurationError, /is missing assistant_id\z/)
      end

      it "treats a blank value as missing" do
        expect { described_class.new(key, **attributes, api_key: "  ") }
          .to raise_error(described_class::ConfigurationError, /is missing api_key/)
      end
    end

    describe "extra keys" do
      let(:attributes) { super().merge(graph_id: "react-agent", cerebro_project_slug: "cc") }

      it "ignores fields the application has no use for" do
        expect(assistant.assistant_id).to eq("id-cc")
      end

      # A host sharing one structure with its deployment carries a human-readable label of its
      # own. As a keyword it would silently win over the key the assistant is looked up by.
      context "when an entry carries a name of its own" do
        let(:attributes) { super().merge(name: "Candidate Concierge") }

        it "keeps the key it was constructed with" do
          expect(assistant.key).to eq("candidate-concierge")
        end
      end
    end
  end

  describe "the client" do
    it "is built from the assistant's own settings" do
      expect(assistant.client.base_url).to eq("https://nip.example.com")
    end

    it "is memoized" do
      expect(assistant.client).to equal(assistant.client)
    end
  end

  describe "delegation" do
    shared_examples "an assistant-scoped call" do |method, args: {}|
      it "supplies the assistant id to the method" do
        expect(client).to receive(method)
          .with(hash_including(assistant_id: "id-cc"))

        assistant.public_send(method, thread_id: "t1", **args)
      end

      it "refuses an assistant id from the caller on the method" do
        expect(client).not_to receive(method)

        expect do
          assistant.public_send(method, thread_id: "t1", assistant_id: "somebody-else", **args)
        end.to raise_error(ArgumentError, /"candidate-concierge" supplies its own assistant_id/)
      end

      it "supplies the full thread_id when thread_id_seed is used" do
        expect(client).to receive(method).with(hash_including(thread_id: "id-cc:t1"))
        expect(client).not_to receive(:thread_exists?)

        assistant.public_send(method, thread_id_seed: "t1", **args)
      end

      it "raises an error if both thread_id and thread_id_seed are passed" do
        expect do
          assistant.public_send(method, thread_id: "id-cc:t1", thread_id_seed: "t1", **args)
        end.to raise_error(ArgumentError, "pass thread_id: or thread_id_seed:, not both")
      end

      it "raises an error if neither thread_id nor thread_id_seed are passed" do
        expect do
          assistant.public_send(method, **args)
        end.to raise_error(ArgumentError, "thread_id: or thread_id_seed: is required")
      end

      context "when legacy_thread_ids is enabled" do
        let(:attributes) { super().merge(legacy_thread_ids: true) }

        it "still passes thread_id through unchanged" do
          expect(client).to receive(method).with(hash_including(thread_id: "my_id"))
          expect(client).not_to receive(:thread_exists?)

          assistant.public_send(method, thread_id: "my_id", **args)
        end

        context "when thread_id id-cc:t1 exists" do
          before do
            allow(client).to receive(:thread_exists?).with(thread_id: "id-cc:t1").and_return(true)
          end

          it "passes id-cc:t1 as the thread_id" do
            expect(client).to receive(method).with(hash_including(thread_id: "id-cc:t1"))

            assistant.public_send(method, thread_id_seed: "t1", **args)
          end
        end

        context "when thread_id id-cc:t1 does not exist" do
          before do
            allow(client).to receive(:thread_exists?).with(thread_id: "id-cc:t1").and_return(false)
          end

          context "when thread_id t1 exists in the system" do
            before do
              allow(client).to receive(:thread_exists?).with(thread_id: "t1").and_return(true)
            end

            it "uses t1 as the id" do
              expect(client).to receive(method).with(hash_including(thread_id: "t1"))

              assistant.public_send(method, thread_id_seed: "t1", **args)
            end
          end

          context "when thread_id_seed does not exist in the system" do
            before do
              allow(client).to receive(:thread_exists?).with(thread_id: "t1").and_return(false)
            end

            it "uses id-cc:t1 as the id" do
              expect(client).to receive(method).with(hash_including(thread_id: "id-cc:t1"))

              assistant.public_send(method, thread_id_seed: "t1", **args)
            end
          end
        end
      end
    end

    shared_examples "a thread-scoped call" do |method, args: {}|
      it "resolves thread_id_seed: to the prefixed thread id" do
        expect(client).to receive(method).with(hash_including(thread_id: "id-cc:t1", **args))
        assistant.public_send(method, thread_id_seed: "t1", **args)
      end

      it "passes thread_id: through unchanged" do
        expect(client).to receive(method).with(hash_including(thread_id: "t1", **args))
        assistant.public_send(method, thread_id: "t1", **args)
      end

      context "when legacy_thread_ids is enabled and only the bare thread exists" do
        let(:attributes) { super().merge(legacy_thread_ids: true) }

        before do
          allow(client).to receive(:thread_exists?).with(thread_id: "id-cc:t1").and_return(false)
          allow(client).to receive(:thread_exists?).with(thread_id: "t1").and_return(true)
        end

        it "continues the legacy thread under its bare id" do
          expect(client).to receive(method).with(hash_including(thread_id: "t1", **args))

          assistant.public_send(method, thread_id_seed: "t1", **args)
        end
      end
    end

    let(:client) { instance_double(NitroIntelligence::Assistants) }

    before { allow(NitroIntelligence::Assistants).to receive(:new).and_return(client) }

    describe "#hand_back_escalation" do
      it_behaves_like "a thread-scoped call", :hand_back_escalation, args: { escalation_id: "esc-1", reviewer_id: "jane", note: "Moved it." }
    end

    describe "#close_escalation" do
      it_behaves_like "a thread-scoped call", :close_escalation, args: { escalation_id: "esc-1", reviewer_id: "jane" }
    end

    describe "#thread_state" do
      it_behaves_like "a thread-scoped call", :thread_state
    end

    describe "#thread_messages" do
      it_behaves_like "a thread-scoped call", :thread_messages
    end

    describe "#under_review" do
      it_behaves_like "a thread-scoped call", :under_review
    end

    describe "#run" do
      it_behaves_like "an assistant-scoped call", :run, args: { messages: ["hi"], context: { a: 1 } }
    end

    describe "#review" do
      it_behaves_like "an assistant-scoped call", :review, args: { reviewer_id: "jane", interrupt_id: "i1", reply: { "action" => "approve" } }
    end
  end

  describe "#thread_id_for" do
    it "raises an error if seed is not passed" do
      expect { assistant.thread_id_for(nil) }
        .to raise_error(described_class::ThreadIdError, "seed is required")
      expect { assistant.thread_id_for("") }
        .to raise_error(described_class::ThreadIdError, "seed is required")
    end

    it "raises an error if seed contains a slash" do
      expect { assistant.thread_id_for("appointments/123") }
        .to raise_error(described_class::ThreadIdError, "seed cannot contain '/'")
    end

    it "raises an error if seed contains non-ASCII characters" do
      expect { assistant.thread_id_for("café") }
        .to raise_error(described_class::ThreadIdError, "seed must be ASCII")
    end

    it "raises an error if seed is longer than max length" do
      longest_seed = "a" * (described_class::MAX_THREAD_ID_LENGTH - "id-cc:".length)

      expect(assistant.thread_id_for(longest_seed).length).to eq(described_class::MAX_THREAD_ID_LENGTH)
      expect { assistant.thread_id_for("#{longest_seed}a") }
        .to raise_error(described_class::ThreadIdError, "thread ID is over 200 characters")
    end

    it "returns prefixed assistant id" do
      expect(assistant.thread_id_for("t1")).to eq("id-cc:t1")
      expect(assistant.thread_id_for(4_561_857)).to eq("id-cc:4561857")
    end
  end

  describe "#seed_from" do
    it "returns bare thread id when passed prefixed id" do
      expect(assistant.seed_from("id-cc:t1")).to eq("t1")
    end

    it "raises an error when the wrong assistant is the prefix" do
      expect { assistant.seed_from("id-other:t1") }
        .to raise_error(described_class::ThreadIdError, "id-other:t1 does not belong to id-cc")
    end

    it "raises an error when bare thread id is passed" do
      expect { assistant.seed_from("t1") }
        .to raise_error(described_class::ThreadIdError, "t1 does not belong to id-cc")
    end

    context "when legacy_thread_ids is enabled" do
      let(:attributes) { super().merge(legacy_thread_ids: true) }

      it "returns a bare thread id unchanged" do
        expect(assistant.seed_from("t1")).to eq("t1")
      end

      it "still raises an error when the wrong assistant is the prefix" do
        expect { assistant.seed_from("id-other:t1") }
          .to raise_error(described_class::ThreadIdError, "id-other:t1 does not belong to id-cc")
      end
    end
  end
end
