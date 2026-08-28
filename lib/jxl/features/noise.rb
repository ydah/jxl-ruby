# frozen_string_literal: true

module JXL
  module Features
    module Noise
      MASK64 = (1 << 64) - 1
      GROUP_SIZE = 256

      class Random
        def initialize(a, b, c, d)
          @s0 = Array.new(8)
          @s1 = Array.new(8)
          @s0[0] = splitmix(((a << 32) + b + 0x9E3779B97F4A7C15) & MASK64)
          @s1[0] = splitmix(((c << 32) + d + 0x9E3779B97F4A7C15) & MASK64)
          1.upto(7) do |index|
            @s0[index] = splitmix(@s0[index - 1])
            @s1[index] = splitmix(@s1[index - 1])
          end
        end

        def fill
          Array.new(8) do |index|
            first = @s0[index]
            second = @s1[index]
            bits = (first + second) & MASK64
            @s0[index] = second
            first ^= (first << 23) & MASK64
            @s1[index] = (first ^ second ^ (first >> 18) ^ (second >> 5)) & MASK64
            bits
          end
        end

        private

        def splitmix(value)
          value = ((value ^ (value >> 30)) * 0xBF58476D1CE4E5B9) & MASK64
          value = ((value ^ (value >> 27)) * 0x94D049BB133111EB) & MASK64
          (value ^ (value >> 31)) & MASK64
        end
      end

      module_function

      def apply(channels, lut, correlation)
        return channels unless lut&.any? { _1.abs > 1e-3 }

        width = channels[0].width
        height = channels[0].height
        random = Array.new(3) { Plane.new(width, height) }
        Num.ceil_div(height, GROUP_SIZE).times do |gy|
          Num.ceil_div(width, GROUP_SIZE).times do |gx|
            fill_group!(random, gx * GROUP_SIZE, gy * GROUP_SIZE)
          end
        end
        filtered = random.map { convolve(_1) }
        add!(channels, filtered, lut, correlation)
      end

      def fill_group!(planes, x0, y0)
        width = [GROUP_SIZE, planes[0].width - x0].min
        height = [GROUP_SIZE, planes[0].height - y0].min
        rng = Random.new(1, 0, x0, y0)
        planes.each do |plane|
          height.times do |y|
            values = random_row(rng, width)
            plane.data[((y0 + y) * plane.width) + x0, width] = values
          end
        end
      end
      private_class_method :fill_group!

      def random_row(rng, width)
        values = []
        values.concat(random_floats(rng.fill)) while values.length + 16 < width
        values.concat(random_floats(rng.fill))
        values.first(width)
      end
      private_class_method :random_row

      def random_floats(words)
        words.pack("Q<*").unpack("L<*").map { |bits| [0x3F80_0000 | (bits >> 9)].pack("L<").unpack1("e") }
      end
      private_class_method :random_floats

      def convolve(source)
        output = Plane.new(source.width, source.height)
        source.height.times do |y|
          source.width.times do |x|
            others = 5.times.sum do |dy|
              5.times.sum do |dx|
                next 0.0 if dx == 2 && dy == 2

                sample(source, x + dx - 2, y + dy - 2)
              end
            end
            output[x, y] = (0.16 * others) - (3.84 * source[x, y])
          end
        end
        output
      end
      private_class_method :convolve

      def add!(channels, random, lut, correlation)
        ytox = correlation.x_ratio(0)
        ytob = correlation.b_ratio(0)
        channels[0].data.length.times do |index|
          x = channels[0].data[index]
          y = channels[1].data[index]
          red = strength(lut, (y + x) * 0.5) * 0.22 *
                ((random[2].data[index] * 127 / 128.0) + (random[0].data[index] / 128.0))
          green = strength(lut, (y - x) * 0.5) * 0.22 *
                  ((random[2].data[index] * 127 / 128.0) + (random[1].data[index] / 128.0))
          combined = red + green
          channels[0].data[index] += red - green + (ytox * combined)
          channels[1].data[index] += combined
          channels[2].data[index] += ytob * combined
        end
        channels
      end
      private_class_method :add!

      def strength(lut, value)
        scaled = [value * 6, 0.0].max
        index = scaled >= 7 ? 6 : scaled.floor
        fraction = scaled >= 7 ? 1.0 : scaled - index
        Num.clamp(lut[index] + ((lut[index + 1] - lut[index]) * fraction), 0.0, 1.0)
      end
      private_class_method :strength

      def sample(plane, x, y) = plane[mirror(x, plane.width), mirror(y, plane.height)]
      private_class_method :sample

      def mirror(value, size)
        value %= 2 * size
        value < size ? value : (2 * size) - value - 1
      end
      private_class_method :mirror
    end
  end
end
