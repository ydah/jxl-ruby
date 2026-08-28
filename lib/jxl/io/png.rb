# frozen_string_literal: true

require "zlib"

module JXL
  module IO
    module PNG
      SIGNATURE = "\x89PNG\r\n\x1A\n".b

      module_function

      def dump(image) # rubocop:disable Metrics/AbcSize
        planes, colour_type = output_planes(image)
        header = [image.width, image.height, 8, colour_type, 0, 0, 0].pack("N2C5")
        pixels = (image.width * image.height).times.flat_map do |pixel|
          planes.map { (Num.clamp(_1.data[pixel], 0.0, 1.0) * 255).round }
        end
        stride = image.width * planes.length
        rows = pixels.each_slice(stride).map { "\0".b + _1.pack("C*") }.join
        SIGNATURE + chunk("IHDR", header) + chunk("iCCP", icc(image)) +
          chunk("IDAT", Zlib::Deflate.deflate(rows)) + chunk("IEND", "".b)
      end

      def load(data) # rubocop:disable Metrics/AbcSize,Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity
        raise FormatError, "invalid PNG signature" unless data.start_with?(SIGNATURE)

        chunks = read_chunks(data)
        width, height, depth, colour, compression, filter, interlace = chunks.fetch("IHDR").first.unpack("N2C5")
        unless depth == 8 && [0, 2, 4, 6].include?(colour) && [compression, filter, interlace].all?(&:zero?)
          raise UnsupportedFeatureError, "only non-interlaced 8-bit PNG input is supported"
        end

        components = { 0 => 1, 2 => 3, 4 => 2, 6 => 4 }.fetch(colour)
        stride = width * components
        raw = Zlib::Inflate.inflate(chunks.fetch("IDAT").join)
        raise TruncatedError, "PNG pixels are truncated" unless raw.bytesize == height * (stride + 1)

        previous = Array.new(stride, 0)
        pixels = height.times.flat_map do |row|
          start = row * (stride + 1)
          type = raw.getbyte(start)
          scanline = unfilter(raw.byteslice(start + 1, stride).bytes, previous, components, type)
          previous = scanline
        end
        colour_components = [components, 3].min
        channels = colour_components.times.map do |channel|
          pixels.drop(channel).each_slice(components).map(&:first)
        end
        channels = [channels.first] * 3 if colour_components < 3
        planes = channels.map do |values|
          Plane.new(width, height).tap { |plane| plane.data.replace(values.map { _1 / 255.0 }) }
        end
        Image.new(width:, height:, channels: planes, metadata: Headers::ImageMetadata.defaults)
      rescue KeyError, Zlib::Error => e
        raise FormatError, "invalid PNG: #{e.message}"
      end

      def chunk(type, data)
        body = type.b + data
        [data.bytesize].pack("N") + body + [Zlib.crc32(body)].pack("N")
      end
      private_class_method :chunk

      def output_planes(image)
        grayscale = image.num_color_channels == 1
        colour = grayscale ? [image.channels.first] : image.channels.first(3)
        alpha_index = image.metadata.extra_channels.index { _1.type.zero? }
        alpha = image.extra_channels[alpha_index] if alpha_index
        colour_type = if grayscale
                        alpha ? 4 : 0
                      else
                        alpha ? 6 : 2
                      end
        [alpha ? colour + [alpha] : colour, colour_type]
      end
      private_class_method :output_planes

      def read_chunks(data)
        chunks = Hash.new { |hash, key| hash[key] = [] }
        offset = SIGNATURE.bytesize
        while offset < data.bytesize
          raise TruncatedError, "PNG chunk is truncated" if offset + 12 > data.bytesize

          length = data.unpack1("N", offset:)
          type = data.byteslice(offset + 4, 4)
          payload = data.byteslice(offset + 8, length)
          crc = data.unpack1("N", offset: offset + 8 + length)
          raise TruncatedError, "PNG chunk is truncated" unless payload && crc
          raise FormatError, "invalid PNG checksum" unless Zlib.crc32(type + payload) == crc

          chunks[type] << payload
          offset += length + 12
        end
        chunks
      end
      private_class_method :read_chunks

      def unfilter(bytes, previous, components, type) # rubocop:disable Metrics/CyclomaticComplexity
        bytes.each_index do |index|
          left = index >= components ? bytes[index - components] : 0
          top = previous[index]
          top_left = index >= components ? previous[index - components] : 0
          predictor = case type
                      when 0 then 0
                      when 1 then left
                      when 2 then top
                      when 3 then (left + top) / 2
                      when 4 then paeth(left, top, top_left)
                      else raise FormatError, "invalid PNG filter"
                      end
          bytes[index] = (bytes[index] + predictor) & 255
        end
        bytes
      end
      private_class_method :unfilter

      def paeth(left, top, top_left)
        base = left + top - top_left
        distances = [(base - left).abs, (base - top).abs, (base - top_left).abs]
        [left, top, top_left][distances.index(distances.min)]
      end
      private_class_method :paeth

      def icc(image)
        raise ArgumentError, "image has no ICC profile" unless image.icc_profile

        "jxl\0\0".b + Zlib::Deflate.deflate(image.icc_profile)
      end
      private_class_method :icc
    end
  end
end
