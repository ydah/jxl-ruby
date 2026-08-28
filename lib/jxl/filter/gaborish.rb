# frozen_string_literal: true

module JXL
  module Filter
    module Gaborish
      module_function

      def apply(channels, loop_filter)
        return channels unless loop_filter.gaborish

        channels.first(3).each_with_index.map do |plane, channel|
          convolve(plane, loop_filter.gaborish_weights[channel])
        end + channels.drop(3)
      end

      def convolve(source, weights)
        side, diagonal = weights
        normalization = 1.0 / (1.0 + (4 * (side + diagonal)))
        output = Plane.new(source.width, source.height)
        source.height.times do |y|
          source.width.times do |x|
            sides = sample(source, x - 1, y) + sample(source, x + 1, y) +
                    sample(source, x, y - 1) + sample(source, x, y + 1)
            diagonals = sample(source, x - 1, y - 1) + sample(source, x + 1, y - 1) +
                        sample(source, x - 1, y + 1) + sample(source, x + 1, y + 1)
            output[x, y] = (source[x, y] + (side * sides) + (diagonal * diagonals)) * normalization
          end
        end
        output
      end

      def sample(plane, x, y) = plane[Num.clamp(x, 0, plane.width - 1), Num.clamp(y, 0, plane.height - 1)]
      private_class_method :sample
    end
  end
end
