require "erb"
require "json"
require "net/http"
require "securerandom"

# Reads back what the client recorded in the end-to-end Cerebro project, through Langfuse's public
# API. Cerebro runs Langfuse v4 with event-only reads, which serve no trace endpoints: a trace is
# read as its observations, from Observations API v2, and its scores from Scores API v3.
class CerebroReader
  # Cerebro ingests exported observations and scores asynchronously, so a flushed one can take a
  # while to become readable.
  TIMEOUT = 300
  POLL_INTERVAL = 3
  # Observations API v2 requires a start-time window. The trace ID already isolates a run's
  # observations, and their start times come from this runner's clock, so the window, fixed when a
  # read begins, only has to reach back over the requests that came before it.
  START_TIME_WINDOW = 600
  # Attempts at a request that reads or deletes, when Cerebro or the network fails it transiently.
  ATTEMPTS = 3
  # Failures to reach Cerebro at all, which a retry can get past.
  NETWORK_ERRORS = [
    Net::OpenTimeout, Net::ReadTimeout, Errno::ECONNREFUSED, Errno::ECONNRESET, EOFError, SocketError,
    OpenSSL::SSL::SSLError
  ].freeze
  OBSERVATION_FIELDS = "core,basic,time,io,metadata,model,usage,prompt,metrics,trace_context".freeze
  SCORE_FIELDS = "core,details,subject".freeze

  # A rate limit, a server error, a query Cerebro gave up on, or a network failure, which a poll
  # retries.
  class TransientError < StandardError; end
  class NotFoundError < StandardError; end

  # Observations API v2 returns input and output as the raw strings Cerebro stored, JSON or not.
  def self.parse(value)
    JSON.parse(value)
  rescue JSON::ParserError, TypeError
    value
  end

  def initialize(project)
    @project = project
    @prompt_fixtures = []
  end

  # The trace's observations, once the block accepts them.
  def observations(trace_id, &)
    from = (Time.now - START_TIME_WINDOW).utc.iso8601
    to = (Time.now + TIMEOUT + START_TIME_WINDOW).utc.iso8601
    poll("observations of trace #{trace_id}", ready: ->(data) { data.any? && yield(data) }) do
      get(
        "/api/public/v2/observations",
        traceId: trace_id, fields: OBSERVATION_FIELDS, limit: 100, fromStartTime: from, toStartTime: to
      ).fetch("data")
    end
  end

  # The trace's scores, once the block accepts them.
  def scores(trace_id, &)
    poll("scores of trace #{trace_id}", ready: ->(data) { data.any? && yield(data) }) do
      get("/api/public/v3/scores", traceId: trace_id, fields: SCORE_FIELDS).fetch("data")
    end
  end

  # Langfuse's reference to a file uploaded through its media API.
  MEDIA_REFERENCE = /@@@langfuseMedia:type=[^|]+\|id=([^|]+)\|source=bytes@@@/

  # A prompt the specs use, and the version each of its definitions has.
  PromptFixture = Data.define(:name, :versions)

  # Saves a prompt with a version for each definition, in order, under a name of this run's own. A
  # run that shared a prompt with another could find a label moved to the other's version between
  # saving its own and the client reading it. {#delete_prompt_fixtures} deletes them.
  def prompt_fixture(name, *definitions)
    name = "#{name} #{SecureRandom.hex(6)}"
    @prompt_fixtures.push(name)
    versions = definitions.map { post("/api/public/v2/prompts", { **_1, name: }).fetch("version") }
    PromptFixture.new(name:, versions:)
  end

  # Deletes every prompt {#prompt_fixture} saved, with all their versions.
  def delete_prompt_fixtures
    @prompt_fixtures.each { delete("/api/public/v2/prompts/#{ERB::Util.url_encode(_1)}") }
    @prompt_fixtures.clear
  end

  # The contents of the file a media reference points to, downloaded from where Cerebro stored it.
  def media(reference)
    id = reference[MEDIA_REFERENCE, 1] or raise ArgumentError, "not a media reference: #{reference}"
    url = URI(get("/api/public/media/#{ERB::Util.url_encode(id)}").fetch("url"))
    response = Net::HTTP.get_response(url)
    raise "Downloading media #{id} answered #{response.code}: #{response.body}" unless response.is_a?(Net::HTTPSuccess)

    response.body.b
  end

  # Creates the dataset unless it exists.
  def ensure_dataset(name)
    get("/api/public/v2/datasets/#{ERB::Util.url_encode(name)}")
  rescue NotFoundError
    post("/api/public/v2/datasets", { name:, description: "Written by the nitro-intelligence.rb end-to-end specs." })
  end

  def dataset_item(id)
    get("/api/public/dataset-items/#{ERB::Util.url_encode(id)}")
  end

  # Deletes the item, if it exists.
  def delete_dataset_item(id)
    delete("/api/public/dataset-items/#{ERB::Util.url_encode(id)}")
  end

private

  def poll(description, ready:)
    deadline = Time.now + TIMEOUT
    last_seen = "nothing yet"

    loop do
      begin
        data = yield
        return data if ready.call(data)

        last_seen = JSON.pretty_generate(data)
      rescue TransientError => e
        last_seen = e.message
      end
      raise "Cerebro had no complete #{description} after #{TIMEOUT}s. Last seen: #{last_seen}" if Time.now > deadline

      sleep POLL_INTERVAL
    end
  end

  # Deletes what the path names, if it exists.
  def delete(path)
    perform(Net::HTTP::Delete.new(uri(path)))
  rescue NotFoundError
    nil
  end

  def get(path, **query)
    perform(Net::HTTP::Get.new(uri(path, query)))
  end

  def post(path, body)
    request = Net::HTTP::Post.new(uri(path), "Content-Type" => "application/json")
    request.body = JSON.generate(body)
    perform(request)
  end

  def uri(path, query = {})
    URI("#{NitroIntelligence.config.observability_base_url.chomp('/')}#{path}").tap do |uri|
      uri.query = URI.encode_www_form(query) if query.any?
    end
  end

  # Retries a read or delete that failed transiently. A create is sent once, since a retry after a
  # lost response could create it twice.
  def perform(request)
    attempts = request.is_a?(Net::HTTP::Post) ? 1 : ATTEMPTS
    attempts.times do |attempt|
      return send_request(request)
    rescue TransientError
      raise if attempt == attempts - 1

      sleep POLL_INTERVAL
    end
  end

  # Langfuse answers a query it gave up on under load with 422. Any other client error means the
  # request itself is wrong, as a retired endpoint's 404 is, so it fails at once rather than being
  # mistaken for data not ingested yet.
  # A delete answers 204, with no body.
  def parse_body(response)
    JSON.parse(response.body) if response.body.present?
  end

  def send_request(request)
    request["Authorization"] = "Basic #{@project.auth_token}"
    begin
      response = Net::HTTP.start(request.uri.host, request.uri.port, use_ssl: request.uri.scheme == "https") do |http|
        http.request(request)
      end
    rescue *NETWORK_ERRORS => e
      raise TransientError, "Cerebro could not be reached: #{e.class}: #{e.message}"
    end

    case response
    when Net::HTTPSuccess then parse_body(response)
    when Net::HTTPNotFound then raise NotFoundError, "#{request.path}: #{response.body}"
    when Net::HTTPTooManyRequests, Net::HTTPUnprocessableEntity, Net::HTTPServerError
      raise TransientError, "Cerebro answered #{response.code}: #{response.body}"
    else raise "Cerebro answered #{request.method} #{request.path} with #{response.code}: #{response.body}"
    end
  end
end
