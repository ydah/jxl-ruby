# frozen_string_literal: true

module JXL
  BasicInfo = Data.define(:width, :height, :metadata, :container, :bits_consumed) do
    def self.read(data, max_pixels: 100_000_000)
      container = Container::Parser.new(data, ignore_brob: true)
      stream = container.codestream
      raise SignatureError, "invalid codestream signature" unless stream.start_with?(Container::Signature::CODESTREAM)

      reader = Bit::Reader.new(stream, 2)
      size = Headers::SizeHeader.read(reader, max_pixels:)
      metadata = Headers::ImageMetadata.read(reader, max_pixels:)
      new(width: size.width, height: size.height, metadata:, container:, bits_consumed: reader.bits_read)
    end
  end
end
