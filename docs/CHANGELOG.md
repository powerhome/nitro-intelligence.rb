# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [5.1.0](https://github.com/powerhome/nitro-intelligence.rb/compare/v5.0.1...v5.1.0) (2026-12-21)


### Added

* **assistants:** Build thread IDs from assistant IDs to prevent conflicts ([#327](https://github.com/powerhome/nitro-intelligence.rb/issues/327)) ([3a03916](https://github.com/powerhome/nitro-intelligence.rb/commit/3a0391643875ae1fcb104e3d3bbe89eb2f7d1bc9))

## [5.0.1](https://github.com/powerhome/nitro-intelligence.rb/compare/v5.0.0...v5.0.1) (2026-12-14)


### Fixed

* **deps:** update dependency opentelemetry-sdk to "&gt;= 1.10", "&lt; 1.15" ([#319](https://github.com/powerhome/nitro-intelligence.rb/issues/319)) ([e1ac988](https://github.com/powerhome/nitro-intelligence.rb/commit/e1ac988654704f1cd352f2aded790cffb9172d7f))

## [5.0.0](https://github.com/powerhome/nitro-intelligence.rb/compare/v4.5.0...v5.0.0) (2026-12-08)


### ⚠ BREAKING CHANGES

* **assistants:** `NitroIntelligence::Assistants` no longer documents hooks for subclasses: `resume_run` is removed, and `get_thread`, `interrupted?` and `get_thread_state` are private methods that may change in any release. Subclassing `Assistants` is not supported; call `#thread_state`, `#under_review`, `#run` and `#review` instead.
* **assistants:** `#await_run` is removed from `Assistants` and `Assistant`. Use `#run(...).reply`.
* **assistants:** `#tool_calls_under_review` is removed from `Assistants` and `Assistant`. Use `#under_review(thread_id:)&.tool_calls.to_a`.
* **assistants:** `#tool_calls_pending_review` is removed from `Assistants` and `Assistant`. Use `#under_review(thread_id:)&.tool_calls.to_a`, which reports only the calls a reviewer has to decide.
* **assistants:** `#review_tool_calls` is removed from `Assistants` and `Assistant`. Use `#review(tool_calls:, reviewer_id:, interrupt_id:)`, which requires a reviewer and returns the resumed run's `RunResult`.

### Refactoring

* **assistants:** remove `#await_run` ([ba79fc0](https://github.com/powerhome/nitro-intelligence.rb/commit/ba79fc002d2be2eab5d668285805627acf165fe9))
* **assistants:** remove `#review_tool_calls` ([ba79fc0](https://github.com/powerhome/nitro-intelligence.rb/commit/ba79fc002d2be2eab5d668285805627acf165fe9))
* **assistants:** remove `#tool_calls_pending_review` ([ba79fc0](https://github.com/powerhome/nitro-intelligence.rb/commit/ba79fc002d2be2eab5d668285805627acf165fe9))
* **assistants:** remove `#tool_calls_under_review` ([ba79fc0](https://github.com/powerhome/nitro-intelligence.rb/commit/ba79fc002d2be2eab5d668285805627acf165fe9))
* **assistants:** remove the 4.x deprecations ([#295](https://github.com/powerhome/nitro-intelligence.rb/issues/295)) ([ba79fc0](https://github.com/powerhome/nitro-intelligence.rb/commit/ba79fc002d2be2eab5d668285805627acf165fe9))

## [4.5.0](https://github.com/powerhome/nitro-intelligence.rb/compare/v4.4.0...v4.5.0) (2026-12-03)


### Added

* **assistants:** Assistants#hand_back_escalation and #close_escalation ([d4663c5](https://github.com/powerhome/nitro-intelligence.rb/commit/d4663c5a2c0e7934d1b6e4d9657ea0ed35086ef6))
* **assistants:** read and resolve escalations to a person ([#232](https://github.com/powerhome/nitro-intelligence.rb/issues/232)) ([d4663c5](https://github.com/powerhome/nitro-intelligence.rb/commit/d4663c5a2c0e7934d1b6e4d9657ea0ed35086ef6))
* **deps:** support Active Support 8 [security] ([#209](https://github.com/powerhome/nitro-intelligence.rb/issues/209)) ([2da6425](https://github.com/powerhome/nitro-intelligence.rb/commit/2da642581dcc402e79d2e91b31d20ee9a151ae64))
* **deps:** support MiniMagick 5 while retaining 4.x compatibility ([#215](https://github.com/powerhome/nitro-intelligence.rb/issues/215)) ([2775ced](https://github.com/powerhome/nitro-intelligence.rb/commit/2775ced7bcec66f06fadcb2e1243271ce585339f))


### Fixed

* **deps:** use langfuse-rb 0.12.4's seeded roots instead of our copy ([#165](https://github.com/powerhome/nitro-intelligence.rb/issues/165)) ([c58feb3](https://github.com/powerhome/nitro-intelligence.rb/commit/c58feb336d297640ca91a21be4c280d64e01c33a))
* pin `benchmark` to `0.5.0` so MiniMagick 4 loads on Ruby 4. ([2da6425](https://github.com/powerhome/nitro-intelligence.rb/commit/2da642581dcc402e79d2e91b31d20ee9a151ae64))
* require `json < 3` because Active Support 7.1 through 8.0 pass the obsolete `quirks_mode` option to the JSON encoder. ([2da6425](https://github.com/powerhome/nitro-intelligence.rb/commit/2da642581dcc402e79d2e91b31d20ee9a151ae64))

## [4.4.0](https://github.com/powerhome/nitro-intelligence.rb/compare/v4.3.2...v4.4.0) (2026-12-02)


### Added

* **embeddings:** take a per-request instruction on embed_query ([#241](https://github.com/powerhome/nitro-intelligence.rb/issues/241)) ([dadc251](https://github.com/powerhome/nitro-intelligence.rb/commit/dadc251ea2e0b58b48fe4ed4378fd9787e29474a))
* **models:** take models the app does not list from the gateway's model info ([#223](https://github.com/powerhome/nitro-intelligence.rb/issues/223)) ([25a4a11](https://github.com/powerhome/nitro-intelligence.rb/commit/25a4a11cb4d3bc9c40dba0f15702fed2dcc0e5ad))


### Fixed

* **deps:** allow openai 0.86 through 1.x ([#267](https://github.com/powerhome/nitro-intelligence.rb/issues/267)) ([cdce0c2](https://github.com/powerhome/nitro-intelligence.rb/commit/cdce0c2b586d1c467e7701bf4d3325716f483f7d))

## [4.3.2](https://github.com/powerhome/nitro-intelligence.rb/compare/v4.3.1...v4.3.2) (2026-11-23)


### Fixed

* **embeddings:** stop Cerebro double-counting embedding usage ([#222](https://github.com/powerhome/nitro-intelligence.rb/issues/222)) ([93e076c](https://github.com/powerhome/nitro-intelligence.rb/commit/93e076c681d54e3d1baa789f4d74ada24637a3d1))

## [4.3.1](https://github.com/powerhome/nitro-intelligence.rb/compare/v4.3.0...v4.3.1) (2026-11-11)


### Fixed

* record the cached-input and cache-write tokens a chat generation reports in Cerebro ([#211](https://github.com/powerhome/nitro-intelligence.rb/issues/211)) ([460a10f](https://github.com/powerhome/nitro-intelligence.rb/commit/460a10f2fb3b2a04ad28369eeec71ebadc3318a4))
* record the reasoning tokens a chat generation spent ([#211](https://github.com/powerhome/nitro-intelligence.rb/issues/211)) ([460a10f](https://github.com/powerhome/nitro-intelligence.rb/commit/460a10f2fb3b2a04ad28369eeec71ebadc3318a4))
* show a chat generation's reasoning in Cerebro's formatted view ([#212](https://github.com/powerhome/nitro-intelligence.rb/issues/212)) ([d7ffc8d](https://github.com/powerhome/nitro-intelligence.rb/commit/d7ffc8dc42d666af09d4f2ccade997b0345959d1))

## [4.3.0](https://github.com/powerhome/nitro-intelligence.rb/compare/v4.2.0...v4.3.0) (2026-11-11)


### Added

* embed queries and documents with tracing and cost ([#199](https://github.com/powerhome/nitro-intelligence.rb/issues/199)) ([8136c50](https://github.com/powerhome/nitro-intelligence.rb/commit/8136c5076c0f39698bb2d93dd535aad6efbd343e))
* Expose Cerebro prompts ([#201](https://github.com/powerhome/nitro-intelligence.rb/issues/201)) ([b56cea8](https://github.com/powerhome/nitro-intelligence.rb/commit/b56cea839c7b32aeb6c490ff0c3316f5e7117b21))
* rerank documents against a query with tracing and cost ([#202](https://github.com/powerhome/nitro-intelligence.rb/issues/202)) ([4f59f4d](https://github.com/powerhome/nitro-intelligence.rb/commit/4f59f4d3458694e3ff45338a2decb973c6015e60))

## [4.2.0](https://github.com/powerhome/nitro-intelligence.rb/compare/v4.1.1...v4.2.0) (2026-11-10)


### Added

* let applications trace their own steps alongside the gem's requests ([#198](https://github.com/powerhome/nitro-intelligence.rb/issues/198)) ([dd45726](https://github.com/powerhome/nitro-intelligence.rb/commit/dd457262545752064030755591cd40b265b1cae3))
* let Reporter#score take observation_id, comment and metadata to ([dd45726](https://github.com/powerhome/nitro-intelligence.rb/commit/dd457262545752064030755591cd40b265b1cae3))
* **observability:** add project client flush ([#206](https://github.com/powerhome/nitro-intelligence.rb/issues/206)) ([0303034](https://github.com/powerhome/nitro-intelligence.rb/commit/0303034e5586e3fdfa0704be1899b93cbf8b90ce))


### Fixed

* **observability:** share one project client registry and one client per ([0303034](https://github.com/powerhome/nitro-intelligence.rb/commit/0303034e5586e3fdfa0704be1899b93cbf8b90ce))
* use the final image when Gemini also returns thought images ([#205](https://github.com/powerhome/nitro-intelligence.rb/issues/205)) ([1ce6b50](https://github.com/powerhome/nitro-intelligence.rb/commit/1ce6b501e7d374de6b39a1d7cabe3314de69c01c))

## [4.1.1](https://github.com/powerhome/nitro-intelligence.rb/compare/v4.1.0...v4.1.1) (2026-11-05)


### Fixed

* reject a model of the wrong type before sending a request ([#181](https://github.com/powerhome/nitro-intelligence.rb/issues/181)) ([c84955d](https://github.com/powerhome/nitro-intelligence.rb/commit/c84955d9b3751f1c456ff1e03df48fa962204b7e))

## [4.1.0] - 2026-11-04

### Added

- A Cerebro project can now opt in to content masking with `"mask_content" => true` in `observability_projects`. For a masked project the input and output of every observed request are recorded as `[masked]`, a failure records its error class without its message, and no media is uploaded; model, usage, cost, prompt link, metadata and the gateway call ID are still recorded. Masking is applied by the gem on every write rather than through langfuse-rb's `mask`, which is read from process-global configuration and so cannot differ between projects. A masked project's requests also send `x-litellm-enable-message-redaction`, so the inference gateway redacts their messages and responses from its own logs. Projects that do not set the flag are unchanged. (#169)
- `Client#decide` asks a decision model `noul`, `choice` and `score` questions over the gateway's System One route (`POST /v1/systemone`) and returns a `NitroIntelligence::Decision` of typed answers keyed by question name. With observability, each call is recorded in Cerebro as a generation with its cost. Decision models are configured in `model_config` with the type `decision` and a `default_decision_model`. (#178)
- A stated public API: what the API reference generated by YARD documents is public and follows Semantic Versioning. It includes, and the guides now explain, what applications already relied on without it being written down: `Reporter#create_dataset_item`, the `current_revision` setting, `NitroIntelligence.project_client_registry` and a project's `id` and `auth_token`, the errors a request raises for a prompt it cannot use, `Image#mime_type`, `#width` and `#height`, and the hooks a subclass of `Assistants` may call. Everything else is marked `@api private`, left out of the reference, and may change in any release. (#180)

### Fixed

- A `parameters` or `request_options` hash, or a message, passed to several requests is left unchanged, so what one request adds to it is no longer sent with the next: its default messages, gateway headers and spend-logs metadata, a managed prompt's instructions and name, the values a chat prompt was compiled with, or the media references that replace images in its recording. (#178)
- Text-to-speech uploads are labeled as output instead of input. (#173)
- Image and audio uploads now include the generation's observation ID so Cerebro can display them in the correct observation preview. `Observability::UploadHandler#upload` now requires `observation_id:`. (#167)

## [4.0.0] - 2026-10-28

See [Upgrading to 4.0](ASSISTANTS.md#upgrading-to-40).

### Changed

- **Breaking:** `Assistants#await_run` (and `Assistant#await_run`) returns `nil` when the run paused for review, and when it ended without an AI reply, where it returned the last message's content: a draft awaiting review, a tool-calling turn's text, or `""`. A caller that sent whatever it returned would send a draft nobody had reviewed. A reply given as content blocks is returned as its joined text, not the raw Array. The method keeps its name and arguments, and is now `run(...).reply`. Upgrade before any assistant turns reply review on. With a delivery tool configured, the platform sends the reply itself: the reply `#run`, `#await_run` and `#review` return is for display and records, and must not be sent again.
- **Breaking:** resumes are keyed by the interrupt they answer, `command.resume = {"<interrupt id>" => {"decisions" => [...]}}`, so a resume never decides a pause that appeared after it was read. `#review_tool_calls` raises `Assistants::ReviewSupersededError`, a `ThreadResumptionError`, when the resumed run shows its decisions were not applied; a resume Assistants refuses is still raised with the response body as its message.
- `#review_tool_calls` and `#tool_calls_under_review` read the pause through `PendingReview`. On a thread paused on its reply, `#tool_calls_under_review` returns `[]` and `#review_tool_calls` raises its usual "has no tool calls awaiting review", where both raised that no tool call matched `__reply__`. `#review_tool_calls` also takes a list of reviews that each carry their tool call's `id`, and optional `reviewer_id:` and `reviewed_at:`, sent in the resume run's `config.metadata`.
- The client no longer retries failed requests by default. openai-ruby retried each `429`, `408`, `409` and `5xx` twice within about two seconds, which turned every rate-limited request into three rejected calls on top of any retries the caller made. Retries and the request timeout can now be set for every client (`inference_max_retries`, `inference_timeout`), for one client (`NitroIntelligence::Client.new(inference_max_retries:, inference_timeout:)`) or for one request (`request_options: { max_retries:, timeout: }`); set `inference_max_retries` to restore retries for every client. `generate_image` now keeps its image configuration when the caller passes `request_options`; before, the caller's options replaced it, dropping the requested aspect ratio and resolution. (#157)

### Added

- Reply review, for assistants that hold their final reply for review (`__reply__`), and the delivery status of replies the platform delivers through the assistant's delivery tool. See [ASSISTANTS.md](ASSISTANTS.md).
- `Assistants#run` (and `Assistant#run`) returns a `NitroIntelligence::RunResult`: `reply` (the run's final AI message with text and no tool calls; `nil` while paused or after a rejected reply), `interrupted?`, `review`, `delivery`, `messages` and `raw`.
- `RunResult#delivery` reads the reply's `response_metadata.delivery` stamp: `status` (`"delivered"`, `"failed"`, or `"pending"` when delivery was cut off before it recorded an outcome), `error`, `attempts`, `result`, `tool`, `delivered_at` and `failed_at`; `nil` when the reply carries no stamp, as without a delivery tool, so read it with `&.`. A draft still stamped `review: {"type": "pending"}` is never returned as `reply`.
- `NitroIntelligence::PendingReview`, what a paused run waits on: `kind`, `interrupt_id`, and either `tool_calls` or `reply` (`content`, `allowed_decisions` from `approve`, `edit` and `reject`, `description`).
- `#under_review` reads the pending review from the thread state.
- `#review` resumes a pause with exactly one of `reply:` or `tool_calls:` and a required `reviewer_id`. A reply review also requires the `interrupt_id` the reviewer was shown, so an approval never decides a newer draft that replaced the one they read; for tool calls it is optional. It validates the decisions before sending, puts `reviewer_id` and `reviewed_at` in the resume run's `config.metadata`, keys the resume by the interrupt it read, and returns the resumed run's `RunResult`.
- `NitroIntelligence.deprecator`, an `ActiveSupport::Deprecation` that a Railtie registers with the Rails application's deprecators, so the host's deprecation settings apply to this gem's warnings.
- `Assistants::ReviewSupersededError`, a `ThreadResumptionError`, raised by `#review` when the thread has moved past the review: it is no longer paused on the given `interrupt_id`, another review resumed it first, or the resumed run shows the decision was not applied.

### Deprecated

Each warns through `NitroIntelligence.deprecator`, and is removed in 5.0. See [Upgrading to 4.0](ASSISTANTS.md#upgrading-to-40).

- `#await_run`: use `#run(...).reply`.
- `#review_tool_calls`: use `#review(tool_calls:, reviewer_id:, interrupt_id:)`.
- `#tool_calls_under_review`: use `#under_review(thread_id:)&.tool_calls.to_a`.
- `#tool_calls_pending_review`: use `#under_review(thread_id:)&.tool_calls.to_a`, which reports only the calls a reviewer has to decide. nitro-web's `VirtualConfirmationAgent::Client` still needs it until the VCA moves onto the platform.

## [3.1.0] - 2026-10-06

### Changed

- Cerebro OpenTelemetry exports now send `x-langfuse-ingestion-version: 4` by default, selecting Langfuse's v4 ingestion path for the migration to `events_only`. Consumers must use v4-compatible observation attributes and roots. (#137)
- Seeded observations now follow the configured OpenTelemetry root sampler instead of being forced sampled by an unexported placeholder parent. `OTEL_TRACES_SAMPLER` and `OTEL_TRACES_SAMPLER_ARG` can therefore reduce or disable seeded-trace export; the default always-on policy continues to export them. (#137)

### Fixed

- Seeded observations now export as actual roots under their deterministic trace ID, so Cerebro retains their trace input and output instead of treating each generation as a child of an unexported placeholder. Calls without a seed retain their ambient parent context. (#137)

### Added

- `NitroIntelligence::Reporter#score` now accepts a `data_type` keyword argument, allowing for `:numeric` (the default), `:boolean`, and `:categorical` scores to be submitted on traces. (#119)
- `LangfuseObserver` records two things a handler could not report before: `model_parameters`, the settings a generation ran under, which matter because a prompt config can change them without the caller ever naming them; and a `level` and `status_message` for a response the endpoint answered but did not finish, which defaults to `WARNING` so that a generation cut off at its token ceiling is findable without sitting among the errors. Both are written only when a handler reports them, so handlers adopt them one at a time and every existing observation is unchanged (#123)

## [3.0.2] - 2026-09-15

### Fixed

- Audio transcriptions now handle models that report usage in seconds.

## [3.0.1] - 2026-09-15

### Fixed

- `#chat` accepted a request carrying no user message and sent it to be inferred, where it could only fail. A chat completion needs a turn for the model to answer -- the model's own chat template is what insists on one, and Qwen's raises `No user query found in messages.` -- so the request cost a round trip and came back as a `400` whose body the client could not read, leaving the caller with `status=400` and nothing pointing at the cause. Such a request is now refused before any inference happens, raising `Observed::ChatHandler::ObservedChatPromptError` with the cause it found: a text prompt contributes only a system message and needs a `message:` from the caller, a chat prompt can carry its own user message and should be given one in Cerebro, and a request with neither is told what to pass. A user message with blank content is refused too, which is marginally stricter than templates that accept one, on the grounds that a blank turn is nearly always a caller bug; content arriving as an array of parts is accepted, since a turn carrying only an image is legitimate. Callers wanting a generation driven by an instruction alone should use `#complete`, which applies no chat template (#108)

## [3.0.0] - 2026-09-13

### Added

- `Assistants#tool_calls_under_review`: the tool calls the thread's interrupt is holding, in the order the platform wants decisions for them, each carrying the `allowed_decisions` a reviewer may take on it. A tool the assistant is not configured to interrupt on runs without review, so one AI message can mix calls under review with calls that are only waiting to be executed; `#tool_calls_pending_review` reports both, and only the calls this reports may be reviewed. A review interface reading it no longer has to fetch the thread state and interpret the interrupt itself to know which decisions to offer (#91)
- `Assistants#review_tool_calls` accepts the `reject` and `respond` actions alongside `approve` and `edit`, and takes an optional `context`, sent with the resumed run as `#await_run` sends its own. `reject` skips the call and tells the model why; `respond` skips it and returns the reviewer's `message` to the model as the tool's result. `edit` arguments are merged over the ones the model asked for, so a reviewer correcting one of them cannot drop the rest by omitting them (#91)

### Changed

- The review collaborators follow the protocol under Fixed: `ToolCallReviewValidator#validate!` takes `tool_calls_under_review` in place of `thread_state` and `pending_tool_calls`, reading the permitted actions off the interrupt rather than off the thread state, so the interrupt is interpreted in one place -- the new `ToolCallReviewInterrupt`, which recovers the tool calls an interrupt is holding and builds the decisions that answer them. `Assistant#review_tool_calls` drops `reviewer_id` to match the client it delegates to, and `Assistant` delegates `tool_calls_under_review` alongside the other thread-scoped calls (#91)

### Removed

- `Assistants#review_tool_calls`'s `reviewer_id` and `reviewed_at` arguments, outright rather than through a deprecation: the platform records neither, and the resume payload it accepts has nowhere to carry them. Nothing can be relying on them, since no review could complete at all before this, so there has never been a working call to pass them to; the one consumer that reaches this area, nitro-web's `ContactCenter::VirtualConfirmationAgent::Client`, overrides `#review_tool_calls` entirely. A call still passing either now raises `ArgumentError` (#91)
- `NitroIntelligence::AgentServer`, `NitroIntelligence.agent_server` and the `agent_server_config` setting, deprecated in 2.4.0 for removal in 3.0. A host still on the old names must move to `NitroIntelligence::Assistants`, `NitroIntelligence.assistants` and `assistants_config` before upgrading: the constant now raises `NameError`, the method `NoMethodError`, and `agent_server_config` is neither readable nor writable. A host that set `agent_server_config` and never set `assistants_config` is left with no configuration at all: `assistants_config` defaults to `{}`, and `Assistants.new` takes `api_key` as a required keyword, so the first `NitroIntelligence.assistants` call raises `ArgumentError: missing keyword: :api_key` before a client is built or a request sent. The failure is immediate rather than deferred, but it names the missing keyword rather than the setting that was removed, so migrate before upgrading rather than after the first exception. `NitroIntelligence.deprecator` goes with them: it existed to carry these three names and nothing else, and its horizon was 3.0, so it has no remaining subject. A future deprecation introduces its own deprecator against its own horizon (#102)

### Fixed

- `Assistants#review_tool_calls` speaks the review protocol Assistants actually implements, so an interrupt can be resumed at all. It validated the reviewer's action against `interrupts[0].value.review_actions` and resumed with `{reviewer_id, reviewed_at, tool_calls}`, neither of which exists on the platform: every assistant runs LangChain's `HumanInTheLoopMiddleware`, which publishes `action_requests` and `review_configs` and resumes with `decisions`. The old key made the permitted actions an empty array, so every review failed validation before a request was sent, and the payload would have been rejected by the server had it got that far. Actions are now validated against the interrupt's `review_configs[].allowed_decisions`, and the resume sends one decision per action request, in the order the middleware matches them. Action requests carry no tool call id, so each is matched back onto the tool calls of the thread's last AI message to recover the id reviews are keyed by. The resumed run carries the caller's `context` for the same reason: it sent `interrupts[0].value.context`, another key the platform never publishes, so a resume always sent `{}` -- wrong for an assistant whose prompt has to be rendered again with its `prompt_variables` once the tool has run (#91)
- `Assistants#review_tool_calls` reads the thread state once. It fetched `/threads/{thread_id}/state` directly and then again inside the `#tool_calls_pending_review` call it passed to the validator, so every review cost two reads of the same state -- and the two could disagree, leaving a review validated against one state and resumed against another. The interrupt is now parsed once, from a single read (#91)

## [2.8.0] - 2026-09-13

### Added

- Observed text-to-speech generations carry the inference gateway's cost as `cost_details`, alongside the chat, image and audio-transcription handlers that already did. Speech was the one modality left out: its endpoint returns a bare `StringIO` rather than a typed model, and the OpenAI SDK attached response metadata only to typed models, so the header the gateway reports cost in never reached us. Fixed upstream in openai/openai-ruby#561 and released in 0.86. Usage details are still absent for speech - token counts come from a response body that a binary endpoint does not have - so these generations carry a cost without a usage breakdown (#99)

### Changed

- The minimum `openai` dependency is now 0.86, raised from 0.79. 0.86 is the first release that exposes `last_response` on the binary responses text-to-speech returns, and on anything older the speech cost is silently never recorded rather than failing loudly (#99)

### Fixed

- `Assistants#await_run` raises `Assistants::RunError` when a run fails inside an HTTP 200 response, instead of returning `nil` as if the agent had nothing to say. The wait endpoint streams, so its status is committed before the run finishes and the failure is reported in the body as `__error__`; the message from the run is carried into the exception. A run that never finished raises the same way. `#review_tool_calls` raises `ThreadResumptionError` for the same condition on the run it resumes, which it previously discarded entirely. A run that pauses for human review without producing text still returns `nil`

## [2.7.0] - 2026-09-10

### Changed

- The base URLs of the three services this gem talks to default to their shared deployments: `inference_base_url` to `https://inference.powerhome.ai`, `observability_base_url` to `https://cerebro.powerhome.ai`, and an `assistants_config` entry's `base_url` to `https://assistants.powerhome.ai`. Every consumer set all three identically at boot, and one that forgot got a client built against an empty base URL - a request to a relative path, failing wherever the underlying SDK happened to notice - rather than a clear failure or the deployment it meant. A host reaching a different deployment still says so and is unaffected. The observability default is ungated: a host's development and staging environments report to Cerebro production too, since there is no one-to-one mapping between an application's environment and a Cerebro instance (#98)
- `base_url` is no longer required anywhere in `assistants_config`. `Assistant::ConfigurationError` no longer names it among an entry's missing fields, and `Assistants.new` no longer raises `"base_url is required"`, so both the registry shape and the single-client shape that predates it reach the shared deployment when the configuration names none. That is the point of the change, but it does mean a `base_url` that is absent or misspelled surfaces when a request is made rather than when the client is built (#98)

## [2.6.0] - 2026-09-04

### Added

- Assistants are addressable by name. When `assistants_config` carries a `definitions` hash, `NitroIntelligence.assistants` returns an `AssistantRegistry`, and `NitroIntelligence.assistants["candidate-concierge"]` resolves one `Assistant`: a client built for that assistant's deployment, plus the `assistant_id` that `await_run` and `review_tool_calls` supply on the caller's behalf. The thread-scoped calls (`thread_state`, `thread_messages`, `tool_calls_pending_review`) delegate untouched, and `assistant.client` reaches the underlying client. A host talking to several assistants previously had to build and hold a client per assistant itself and thread an assistant id through every call. Connection settings shared by every assistant sit at the top level of the configuration and each entry overrides them where it needs to, so a single assistant can be pointed at a review deployment without restating the rest. The key an entry is filed under is what it is looked up by, distinct from any `name` the entry carries for display. An entry may carry keys this gem has no use for - a graph id, an observability project - and they are ignored, so a deployment and the application reading it can share one structure. Credentials are plain attributes on the entry: this gem reads no environment and assumes no naming convention, because how a deployment mounts the Secret `nip-operator` writes is each consumer's choice and resolving it here would encode one consumer's wiring for all of them. A name that resolves without `base_url`, `api_key` or `assistant_id` raises `Assistant::ConfigurationError` naming every missing field at once; an unconfigured name raises `AssistantRegistry::UnknownAssistantError` listing the names that are configured (#94)

### Changed

- `NitroIntelligence.assistants` returns an `AssistantRegistry` only when `assistants_config` carries `definitions`. Configuration without it is read exactly as before - as keyword arguments for a single `Assistants` client, which is what `NitroIntelligence.assistants` still returns - so a host that has not reshaped its configuration is unaffected and needs no coordinated release (#94)

## [2.5.0] - 2026-08-29

### Added

- Record the inference gateway's `x-litellm-response-cost` on observed generations as `cost_details`, so the observability platform reports the cost the gateway calculated instead of inferring one from its own per-project model pricing. The gateway is the only component that knows which deployment actually served a request - the same model group can be served by internal capacity or by any of several third-party providers at materially different rates - so a cost inferred downstream duplicates the price table doing the billing and drifts from it silently. Applies to the observed chat, image and audio-transcription handlers. The input and output components are recorded when the gateway sends them; routes whose cost comes from the upstream provider rather than the gateway's own calculation report only a total. A deployment the gateway has no price for sends no cost header at all, and those generations are left without a cost rather than recorded as free, so an unpriced model is never mistaken for a free one (#84)

### Changed

- The minimum `openai` dependency is now 0.79, raised from 0.58. The gateway reports its cost in an HTTP response header, and `last_response` - the only route to a response's headers from a typed model - was added to the OpenAI SDK in 0.79. On an older SDK the cost is silently never recorded rather than failing loudly, so an application holding an older lock would upgrade `nitro_intelligence` and see no cost at all (#84)

### Fixed

- `Reporter#create_dataset_item` raises `Reporter::DatasetItemError` when the write is rejected, instead of returning the failed response as if it had worked. A rejected write - bad credentials, a malformed item, a dataset that does not exist - was indistinguishable from a successful one, so a caller building a dataset could run an experiment against items that were never stored (#78)

## [2.4.0] - 2026-08-28

### Added

- `Assistants#thread_state` and `Assistants#thread_messages`: read a thread's state, or just its messages, as Assistants reports them. Consumers displaying an existing conversation no longer have to repeat the request, authentication, parsing and error handling the SDK already does. Both raise the new `Assistants::ThreadStateError` when the state cannot be fetched; the error raised by the existing review flows is unchanged (#36)

### Changed

- The agent server is now Nitro Intelligence Assistants. `NitroIntelligence::AgentServer` is `NitroIntelligence::Assistants`, `NitroIntelligence.agent_server` is `NitroIntelligence.assistants`, and the `agent_server_config` setting is `assistants_config`. Documentation refers to the service by that name and defers to the [Nitro Intelligence Assistants documentation](https://portal.powerapp.cloud/docs/default/system/nip-assistants) rather than to the underlying Agent Protocol server (#73)

### Deprecated

- `NitroIntelligence::AgentServer`, `NitroIntelligence.agent_server` and the `agent_server_config` setting. Each still works and warns through `NitroIntelligence.deprecator`; all three are removed in 3.0. `NitroIntelligence::AgentServer` resolves to the `Assistants` class itself rather than to a stand-in for it, so `is_a?`, `===`, `rescue` and the nested error constants all keep working against the old name. A host that sets both `assistants_config` and `agent_server_config` gets `assistants_config`, so a stale legacy setting cannot override the one that replaced it (#73)

## [2.3.0] - 2026-08-26

### Added

- Record an observation's `input` before the request runs, so a request that raises still shows what was sent. Image generation is excluded: its input carries base64 payloads that are only replaced with media references on success (#66)
- Mark a failed observation with `level: "ERROR"` and a `status_message` carrying the exception class and message, and record the inference gateway's `x-litellm-call-id` from the error response as observation metadata. Previously a request that raised left an observation carrying only its name, requested model and metadata, with no indication anything had gone wrong. The exception is still re-raised, so caller behaviour is unchanged (#66)
- Send the observation's trace ID to the inference gateway as `x-litellm-trace-id`, so a trace can be matched to a gateway request even when the request fails and never produces a response body. Sent only on the observed path: the trace ID comes from the observation being recorded, never from whatever tracing context happens to be active, so a client built without an `observability_project_slug` sends none even inside an instrumented host (#66)
- Send `metadata` to the inference gateway as `x-litellm-spend-logs-metadata`, so gateway spend can be attributed to the work that caused it. Sent whenever metadata is set, observed or not, and omitted above 4KB to stay within proxy header limits (#66)
- `session_id` and `tags` parameters, forwarded to the observability platform when set (#66)

## [2.2.0] - 2026-08-13

### Added

- `prompt_fallback_name`, `prompt_fallback_label` and `prompt_fallback_version` parameters: name a fallback prompt to use when the requested `prompt_name` is missing or its lookup fails, so a feature can ship a prompt variant without one existing for every caller. The fallback is looked up at its own label and version, inheriting neither from the requested prompt (#61)

### Changed

- The observed chat, audio-transcription, image and text-to-speech handlers resolve prompts through a shared `Observability::PromptResolver` rather than each fetching from the prompt store (#61)

## [2.1.0] - 2026-07-31

### Added

- Tag inference requests with custom NIP headers (#54)
- Resolve an agent thread's graph from its assistant, which the agent server requires before a new thread's state can be seeded. Adds one assistant lookup per client, and raises `ThreadInitializationError` when the assistant cannot be fetched or has no graph (#58)

### Changed

- Remove malformed wait header (#54)

### Fixed

- Seed new agent threads through the thread state endpoint, so the agent's context includes the messages sent before the run (#58)
- Discard a newly created agent thread when seeding its state fails, so a retry seeds it again instead of silently running without the earlier messages (#58)

## [2.0.0] - 2026-05-20

### Added

- Support text-to-speech (#45)

### Changed

- Rely on stricter 'type' key in model_config to infer model type

## [1.0.1] - 2026-05-08

### Changed
- Correct Portal data (#20)
- Make required HTTParty version less strict (#24)

## [1.0.0] - 2026-04-15

### Added
- Support audio transcription (#6)
- Enable agent server to manage human-in-the-loop threads (#6)

### Changed
- Refactor client into multiple handlers, each specific to a type of inference (#6)
- Require Ruby 3.3 or later (#10)
- Upgrade langfuse-rb to 0.7.0. (#12)

[4.1.0]: https://github.com/powerhome/nitro-intelligence.rb/compare/v4.0.0-nitro_intelligence...v4.1.0-nitro_intelligence
[4.0.0]: https://github.com/powerhome/nitro-intelligence.rb/compare/v3.1.0-nitro_intelligence...v4.0.0-nitro_intelligence
[3.1.0]: https://github.com/powerhome/nitro-intelligence.rb/compare/v3.0.2-nitro_intelligence...v3.1.0-nitro_intelligence
[3.0.2]: https://github.com/powerhome/nitro-intelligence.rb/compare/v3.0.0-nitro_intelligence...v3.0.2-nitro_intelligence
[3.0.1]: https://github.com/powerhome/nitro-intelligence.rb/compare/v3.0.0-nitro_intelligence...v3.0.1-nitro_intelligence
[3.0.0]: https://github.com/powerhome/nitro-intelligence.rb/compare/v2.8.0-nitro_intelligence...v3.0.0-nitro_intelligence
[2.8.0]: https://github.com/powerhome/nitro-intelligence.rb/compare/v2.7.0-nitro_intelligence...v2.8.0-nitro_intelligence
[2.7.0]: https://github.com/powerhome/nitro-intelligence.rb/compare/v2.6.0-nitro_intelligence...v2.7.0-nitro_intelligence
[2.6.0]: https://github.com/powerhome/nitro-intelligence.rb/compare/v2.5.0-nitro_intelligence...v2.6.0-nitro_intelligence
[2.5.0]: https://github.com/powerhome/nitro-intelligence.rb/compare/v2.4.0-nitro_intelligence...v2.5.0-nitro_intelligence
[2.4.0]: https://github.com/powerhome/nitro-intelligence.rb/compare/v2.3.0-nitro_intelligence...v2.4.0-nitro_intelligence
[2.3.0]: https://github.com/powerhome/nitro-intelligence.rb/compare/v2.2.0-nitro_intelligence...v2.3.0-nitro_intelligence
[2.2.0]: https://github.com/powerhome/nitro-intelligence.rb/compare/v2.1.0-nitro_intelligence...v2.2.0-nitro_intelligence
[2.1.0]: https://github.com/powerhome/nitro-intelligence.rb/compare/v2.0.0-nitro_intelligence...v2.1.0-nitro_intelligence
[2.0.0]: https://github.com/powerhome/nitro-intelligence.rb/compare/v1.0.1-nitro_intelligence...v2.0.0-nitro_intelligence
[1.0.1]: https://github.com/powerhome/nitro-intelligence.rb/compare/v1.0.0-nitro_intelligence...v1.0.1-nitro_intelligence
[1.0.0]: https://github.com/powerhome/nitro-intelligence.rb/compare/v0.0.1-nitro_intelligence...v1.0.0-nitro_intelligence
