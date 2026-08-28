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
    end
  end
end
