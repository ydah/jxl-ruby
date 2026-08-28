# frozen_string_literal: true

module JXL
  module IO
    module PFM
      module_function

      def dump(image)
        grayscale = image.num_color_channels == 1
        planes = grayscale ? [image.channels.first] : image.channels.first(3)
        values = []
        (image.height - 1).downto(0) do |y|
          image.width.times do |x|
            planes.each { |plane| values << plane[x, y] }
          end
        end
        "#{grayscale ? 'Pf' : 'PF'}\n#{image.width} #{image.height}\n-1.0\n".b + values.pack("e*")
      end
    end
  end
end
