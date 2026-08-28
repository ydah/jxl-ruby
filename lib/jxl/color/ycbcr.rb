# frozen_string_literal: true

module JXL
  module Color
    module YCbCr
      module_function

      def to_rgb(channels, frame)
        full = channels.first(3).each_with_index.map do |plane, channel|
          hshift, vshift = frame.chroma_subsampling[channel]
          hshift.times { plane = double_horizontal(plane) }
          vshift.times { plane = double_vertical(plane) }
          crop(plane, frame.encoded_width, frame.encoded_height)
        end
        output = Array.new(3) { Plane.new(frame.encoded_width, frame.encoded_height) }
        full[0].data.length.times do |index|
          cb = full[0].data[index]
          y = full[1].data[index] + (128.0 / 255)
          cr = full[2].data[index]
          output[0].data[index] = y + (1.402 * cr)
          output[1].data[index] = y - ((0.114 * 1.772 / 0.587) * cb) - ((0.299 * 1.402 / 0.587) * cr)
          output[2].data[index] = y + (1.772 * cb)
        end
        output + channels.drop(3)
      end

      def double_horizontal(source)
        Plane.new(source.width * 2, source.height).tap do |output|
          source.height.times do |y|
            source.width.times do |x|
              current = 0.75 * source[x, y]
              output[x * 2, y] = current + (0.25 * source[[x - 1, 0].max, y])
              output[(x * 2) + 1, y] = current + (0.25 * source[[x + 1, source.width - 1].min, y])
            end
          end
        end
      end
      private_class_method :double_horizontal

      def double_vertical(source)
        Plane.new(source.width, source.height * 2).tap do |output|
          source.height.times do |y|
            source.width.times do |x|
              current = 0.75 * source[x, y]
              output[x, y * 2] = current + (0.25 * source[x, [y - 1, 0].max])
              output[x, (y * 2) + 1] = current + (0.25 * source[x, [y + 1, source.height - 1].min])
            end
          end
        end
      end
      private_class_method :double_vertical

      def crop(source, width, height)
        return source if source.width == width && source.height == height

        Plane.new(width, height).tap do |output|
          height.times { |y| output.data[y * width, width] = source.data[y * source.width, width] }
        end
      end
      private_class_method :crop
    end
  end
end
