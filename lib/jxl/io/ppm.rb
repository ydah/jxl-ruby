# frozen_string_literal: true

module JXL
  module IO
    module PPM
      module_function

      def dump(image)
        grayscale = image.num_color_channels == 1
        planes = grayscale ? [image.channels.first] : image.channels.first(3)
        pixels = (image.width * image.height).times.flat_map do |pixel|
          planes.map { (Num.clamp(_1.data[pixel], 0.0, 1.0) * 255).round }
        end
        "#{grayscale ? 'P5' : 'P6'}\n#{image.width} #{image.height}\n255\n".b + pixels.pack("C*")
      end

      def load(data) # rubocop:disable Metrics/AbcSize,Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity
        offset = 0
        magic, offset = token(data, offset)
        width, offset = token(data, offset)
        height, offset = token(data, offset)
        maximum, offset = token(data, offset)
        raise FormatError, "unsupported PNM format" unless %w[P5 P6].include?(magic)

        width = Integer(width, 10)
        height = Integer(height, 10)
        maximum = Integer(maximum, 10)
        raise FormatError, "unsupported PNM range" unless maximum.between?(1, 65_535)

        offset += 1
        offset += 1 if data.getbyte(offset - 1) == 13 && data.getbyte(offset) == 10
        count = width * height * (magic == "P6" ? 3 : 1)
        bytes = maximum < 256 ? data.byteslice(offset, count)&.bytes : data.byteslice(offset, count * 2)&.unpack("n*")
        raise TruncatedError, "PNM pixels are truncated" unless bytes&.length == count

        channels = if magic == "P6"
                     3.times.map { |channel| bytes.drop(channel).each_slice(3).map(&:first) }
                   else
                     [bytes] * 3
                   end
        planes = channels.map do |values|
          Plane.new(width, height).tap { |plane| plane.data.replace(values.map { _1 / maximum.to_f }) }
        end
        Image.new(width:, height:, channels: planes, metadata: Headers::ImageMetadata.defaults)
      end

      def token(data, offset) # rubocop:disable Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity
        loop do
          offset += 1 while data.getbyte(offset)&.chr&.match?(/\s/)
          break unless data.getbyte(offset) == 35

          offset = data.index("\n", offset) || data.bytesize
        end
        finish = offset
        finish += 1 while data.getbyte(finish) && !data.getbyte(finish).chr.match?(/\s/)
        raise TruncatedError, "PNM header is truncated" if finish == offset

        [data.byteslice(offset, finish - offset), finish]
      end
      private_class_method :token
    end
  end
end
