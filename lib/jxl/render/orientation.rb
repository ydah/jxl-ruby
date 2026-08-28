# frozen_string_literal: true

module JXL
  module Render
    module Orientation
      module_function

      def apply(image)
        orientation = image.metadata.orientation
        return image if orientation == 1

        width, height = orientation >= 5 ? [image.height, image.width] : [image.width, image.height]
        channels = image.channels.map do |source|
          Plane.new(width, height).tap do |target|
            height.times do |y|
              width.times do |x|
                source_x, source_y = source_coordinates(x, y, source.width, source.height, orientation)
                target[x, y] = source[source_x, source_y]
              end
            end
          end
        end
        image.with(width:, height:, channels:)
      end

      def source_coordinates(x, y, width, height, orientation)
        case orientation
        when 1 then [x, y]
        when 2 then [width - 1 - x, y]
        when 3 then [width - 1 - x, height - 1 - y]
        when 4 then [x, height - 1 - y]
        when 5 then [y, x]
        when 6 then [y, height - 1 - x]
        when 7 then [width - 1 - y, height - 1 - x]
        when 8 then [width - 1 - y, x]
        else raise CorruptError, "invalid orientation"
        end
      end
      private_class_method :source_coordinates
    end
  end
end
