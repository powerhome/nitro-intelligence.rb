require "base64"
require "mini_magick"

require "nitro_intelligence/media/media"

module NitroIntelligence
  # An image, such as {ImageGeneration#generated_image}.
  #
  # @!attribute [r] byte_string
  #   @return [String] the image's contents, as a byte string
  # @!attribute [r] file_extension
  #   @return [String] the image's extension, such as `"png"`, without a dot
  # @!attribute [r] mime_type
  #   @return [String] the image's MIME type, such as `"image/png"`
  class Image < Media
    # @return [Integer] in pixels
    attr_reader :height
    # @return [Integer] in pixels
    attr_reader :width

    # @api private
    def self.from_base64(base64_string)
      # Strip data_uri from string
      base64_string = base64_string.sub(/^data:[^;]*;base64,/, "")
      byte_string = Base64.strict_decode64(base64_string)

      new(byte_string)
    end

    # @api private
    def initialize(file)
      super

      image = MiniMagick::Image.read(StringIO.new(file))

      @mime_type = "image/#{image.type.downcase}"
      @height = image.height
      @width = image.width

      parse_mime_type
    end

  private

    def parse_mime_type
      @file_type, @file_extension = @mime_type.split("/", 2)
    end
  end
end
