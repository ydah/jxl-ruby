# frozen_string_literal: true

module JXL
  module IO
    module PGX
      module_function

      def dump(image)
        raise UnsupportedFeatureError, "PGX requires grayscale without extra channels" \
          unless image.num_color_channels == 1 && image.extra_channels.empty?

        bits = image.metadata.bit_depth.bits_per_sample
        raise UnsupportedFeatureError, "PGX supports at most 16 bits" if bits > 16

        bits = bits <= 8 ? 8 : 16
        maximum = (1 << bits) - 1
        pixels = image.channels.first.data.map { (Num.clamp(_1, 0.0, 1.0) * maximum).round }
        "PG ML + #{bits} #{image.width} #{image.height}\n".b + pixels.pack(bits == 8 ? "C*" : "n*")
      end
    end
  end
end
