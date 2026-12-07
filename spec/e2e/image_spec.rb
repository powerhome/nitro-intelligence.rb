require_relative "e2e_helper"

RSpec.describe "NitroIntelligence::Client#generate_image", :e2e do
  include_context "with a traced request"

  let(:media_reference) { %r{@@@langfuseMedia:type=image/[^|]+\|id=[^|]+\|source=bytes@@@} }

  # Read on each request, so a request made again goes under the trace {#generate} starts for it.
  def image_parameters
    { aspect_ratio: "1:1", resolution: "512", **trace_parameters }
  end

  # Asks for an image, recording the media uploads it starts. The model sometimes answers in text
  # alone, which says nothing about the client, so a request that returns no image is made once more,
  # under a trace of its own, before the example fails on it.
  def generate(&)
    result, uploads = media_uploads(&)
    return [result, uploads] if result.generated_image

    retrace
    media_uploads(&)
  end

  # A missing image is reported with what the model said instead, as the generation recorded it, where
  # the project records content.
  def expect_image(result, generation)
    image = result.generated_image
    masked = CerebroReader.parse(generation["output"]) == "[masked]"
    said = " The generation recorded: #{generation['output']}" unless masked
    expect(image).not_to be_nil, "The model returned no image, twice.#{said}"
    return unless image

    expect(image.mime_type).to start_with("image/")
    expect(image.width).to be_positive
    expect(image.height).to be_positive
    expect(result.trace_id).to eq(trace_id)
  end

  def expect_image_generation(generation, result)
    expect_image(result, generation)
    expect_request(generation, name: "image-generation")
    expect(generation["id"]).to eq(result.observation_id)
    # The gateway serves the image model from Vertex, falling back to Fal, and the generation records
    # whichever served it. Fal reports no token counts, so usage is not checked; the cost is, for
    # presence, since the completion behind the image is not returned to the caller.
    expect(generation["model"]).to eq(E2eHelpers::IMAGE_MODEL).or(start_with("fal_nano_banana/"))
    expect(generation.dig("costDetails", "total")).to be_positive
  end

  # The output refers to the generated image, uploaded to Cerebro in place of its base64.
  def expect_uploaded_output(generation, result)
    references = generation["output"].scan(media_reference)
    expect(references.size).to eq(1)
    expect(generation["output"]).not_to include("base64,")
    expect(cerebro.media(references.first)).to eq(result.generated_image&.byte_string&.b) if references.one?
  end

  # Every subject here is one no existing image is likely to match. The model withholds an image that
  # too closely recites one it learned from, which Vertex reports as IMAGE_RECITATION, and Fal rejects
  # the same plain-shape requests with a content_policy_violation 422. Plain shapes on white, or a square
  # repainted another plain color, trip both often enough to fail the suite.

  # A prompt managed in Cerebro, so the one generation this example pays for also shows the prompt
  # applied as the system message and linked to its version.
  let(:fixture) do
    cerebro.prompt_fixture(
      "nitro-intelligence.rb e2e image",
      { type: "text", prompt: "Draw on a {{background}} background.", config: {}, labels: ["production"] }
    )
  end

  it "draws with a Cerebro prompt as the system message, and records it with the image uploaded to Cerebro" do
    prompt_name = fixture.name
    message = "A red paper kite shaped like a fish, flying above three striped beach huts."
    result, uploads = generate do
      client.generate_image(
        message:,
        parameters: { prompt_name:, prompt_variables: { background: "white" }, **image_parameters }
      )
    end

    generation = recorded_request("image-generation")
    expect_image_generation(generation, result)
    expect(generation).to include("promptName" => prompt_name, "promptVersion" => fixture.versions.first)
    expect(CerebroReader.parse(generation["input"])).to eq(
      [
        { "role" => "system", "content" => "Draw on a white background." },
        { "role" => "user", "content" => [{ "type" => "text", "text" => message }] },
      ]
    )
    expect_uploaded_output(generation, result)
    expect(uploads).to contain_exactly(include("observationId" => generation["id"], "field" => "output"))
  end

  it "edits a target image after a reference image, and records all three uploaded to Cerebro" do
    target = drawn_image(
      background: "#f3ead8",
      shapes: {
        "rectangle 32,40 120,128" => "red", "polygon 140,224 192,136 244,224" => "#2e8b57",
        "circle 72,196 72,172" => "#f2b705"
      }
    )
    reference = drawn_image(
      background: "#fde2e4", shapes: { "circle 128,128 128,56" => "#1f4fd1", "rectangle 0,232 256,256" => "#7a7a7a" }
    )
    message = "Repaint the square in the first image the color of the circle in the second, leaving the other " \
              "shapes as they are."

    result, uploads = generate do
      client.generate_image(
        message:,
        target_image: target, reference_images: [reference], parameters: { resolution: "512", **trace_parameters }
      )
    end

    generation = recorded_request("image-generation")
    expect_image_generation(generation, result)
    # The target and reference images are uploaded too, and the input refers to them in its order.
    expect(generation["input"].scan(media_reference).map { cerebro.media(_1) }).to eq([target.b, reference.b])
    expect(generation["input"]).not_to include("base64,")
    # With no prompt managed in Cerebro, the input is the caller's message alone, with no system message.
    input = CerebroReader.parse(generation["input"])
    expect(input.pluck("role")).to eq(["user"])
    expect(input.first["content"]).to include({ "type" => "text", "text" => message })
    expect_uploaded_output(generation, result)
    expect(uploads.pluck("field")).to contain_exactly("input", "input", "output")
    expect(uploads.pluck("observationId")).to all(eq(generation["id"]))
  end

  context "with a project that masks content" do
    it "records the generation's usage and cost but none of its content, and uploads no image" do
      result, uploads = generate do
        masked_client.generate_image(message: "A small green cactus in a terracotta pot, wearing a knitted blue hat.",
                                     parameters: image_parameters)
      end

      expect(uploads).to be_empty

      generation = recorded_request("image-generation")
      expect_image_generation(generation, result)
      expect_masked(generation)
    end
  end
end
