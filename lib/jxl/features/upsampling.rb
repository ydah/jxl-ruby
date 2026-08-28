# frozen_string_literal: true

module JXL
  module Features
    module Upsampling
      WEIGHTS_PATH = File.join(__dir__, "upsampling_weights.bin")
      COUNTS = [15, 55, 210].freeze

      module_function

      def apply(channels, frame, transform_data)
        factor = frame.upsampling
        return channels if factor == 1

        channels.each_with_index.map do |channel, index|
          channel_factor = index < 3 ? factor : frame.extra_channel_upsampling[index - 3]
          next channel if channel_factor == 1

          weight_index = channel_factor.bit_length - 2
          weights = transform_data.weights[weight_index] || default_weights[weight_index]
          upsample(channel, channel_factor, weights, frame.width, frame.height)
        end
      end

      def upsample(source, factor, weights, width = source.width * factor, height = source.height * factor)
        kernels = kernels(factor, weights)
        output = Plane.new(width, height)
        source.height.times do |y|
          source.width.times do |x|
            neighbourhood = Array.new(25) do |index|
              sample(source, x + (index % 5) - 2, y + (index / 5) - 2)
            end
            minimum, maximum = neighbourhood.minmax
            factor.times do |oy|
              target_y = (y * factor) + oy
              next if target_y >= height

              factor.times do |ox|
                target_x = (x * factor) + ox
                next if target_x >= width

                value = 25.times.sum { |index| neighbourhood[index] * kernels[(oy * factor) + ox][index] }
                output[target_x, target_y] = Num.clamp(value, minimum, maximum)
              end
            end
          end
        end
        output
      end

      def kernels(factor, weights)
        half = factor / 2
        output = Array.new(factor * factor) { Array.new(25) }
        half.times do |ky|
          half.times do |kx|
            5.times do |py|
              5.times do |px|
                i, j = [(5 * kx) + px, (5 * ky) + py].minmax
                weight = weights[(5 * half * i) - (i * (i - 1) / 2) + j - i]
                set_symmetric!(output, factor, kx, ky, px, py, weight)
              end
            end
          end
        end
        output
      end

      def set_symmetric!(kernels, factor, kx, ky, px, py, weight)
        kernels[(ky * factor) + kx][(py * 5) + px] = weight
        kernels[(ky * factor) + factor - 1 - kx][(py * 5) + 4 - px] = weight
        kernels[((factor - 1 - ky) * factor) + kx][((4 - py) * 5) + px] = weight
        kernels[((factor - 1 - ky) * factor) + factor - 1 - kx][((4 - py) * 5) + 4 - px] = weight
      end
      private_class_method :set_symmetric!

      def default_weights
        @default_weights ||= begin
          values = File.binread(WEIGHTS_PATH).unpack("e*")
          offset = 0
          COUNTS.map { |count| values.slice(offset, count).tap { offset += count }.freeze }.freeze
        end
      end
      private_class_method :default_weights

      def sample(plane, x, y)
        plane[mirror(x, plane.width), mirror(y, plane.height)]
      end
      private_class_method :sample

      def mirror(value, size)
        return 0 if size == 1

        value %= 2 * size
        value < size ? value : (2 * size) - value - 1
      end
      private_class_method :mirror
    end
  end
end
