# frozen_string_literal: true

module JXL
  module Features
    QuantizedSpline = Data.define(:deltas, :colour_dct, :sigma_dct)
    SplineSet = Data.define(:quantization_adjustment, :starting_points, :splines)

    module Splines # rubocop:disable Metrics/ModuleLength
      CHANNEL_WEIGHTS = [0.0042, 0.075, 0.07, 0.3333].freeze
      SQRT_HALF = Math.sqrt(0.5)
      SQRT_TWO = Math.sqrt(2.0)

      module_function

      def read(reader, width, height)
        decoder = Entropy::Decoder.read(reader, 6)
        count = decoder.read_uint(2) + 1
        limit = [1 << 20, width * height / 2].min
        raise ResourceLimitError, "too many splines" if count > limit

        starting_points = []
        last_x = last_y = 0
        count.times do |index|
          dx = decoder.read_uint(1)
          dy = decoder.read_uint(1)
          x = index.zero? ? dx : last_x + Num.unpack_signed(dx)
          y = index.zero? ? dy : last_y + Num.unpack_signed(dy)
          validate_position!(x, y)
          starting_points << [x.to_f, y.to_f]
          last_x = x
          last_y = y
        end
        adjustment = Num.unpack_signed(decoder.read_uint(0))
        total_points = count
        splines = Array.new(count) do
          points = decoder.read_uint(3)
          total_points += points
          raise ResourceLimitError, "too many spline control points" if total_points > limit

          deltas = Array.new(points) do
            [Num.unpack_signed(decoder.read_uint(4)),
             Num.unpack_signed(decoder.read_uint(4))]
          end
          colour = Array.new(3) { Array.new(32) { Num.unpack_signed(decoder.read_uint(5)) } }
          sigma = Array.new(32) { Num.unpack_signed(decoder.read_uint(5)) }
          QuantizedSpline.new(deltas:, colour_dct: colour, sigma_dct: sigma)
        end
        decoder.final_state!
        SplineSet.new(quantization_adjustment: adjustment, starting_points:, splines:)
      end

      def apply(channels, set, correlation)
        return channels unless set

        set.splines.each_with_index do |quantized, index|
          spline = dequantize(quantized, set.starting_points[index], set.quantization_adjustment, correlation)
          draw!(channels, spline)
        end
        channels
      end

      def dequantize(quantized, start, adjustment, correlation)
        inv_quant = adjustment >= 0 ? 1.0 / (1.0 + (0.125 * adjustment)) : 1.0 - (0.125 * adjustment)
        points = [start]
        delta_x = delta_y = 0
        x, y = start.map(&:round)
        quantized.deltas.each do |ddx, ddy|
          delta_x += ddx
          delta_y += ddy
          x += delta_x
          y += delta_y
          validate_position!(x, y)
          points << [x.to_f, y.to_f]
        end
        colour = quantized.colour_dct.each_with_index.map do |coefficients, channel|
          coefficients.each_with_index.map do |value, index|
            value * (index.zero? ? SQRT_HALF : 1.0) * CHANNEL_WEIGHTS[channel] * inv_quant
          end
        end
        32.times do |index|
          colour[0][index] += correlation.x_ratio(0) * colour[1][index]
          colour[2][index] += correlation.b_ratio(0) * colour[1][index]
        end
        sigma = quantized.sigma_dct.each_with_index.map do |value, index|
          value * (index.zero? ? SQRT_HALF : 1.0) * CHANNEL_WEIGHTS[3] * inv_quant
        end
        [points, colour, sigma]
      end
      private_class_method :dequantize

      def draw!(channels, spline)
        points, colour_dct, sigma_dct = spline
        curve = catmull_rom(points)
        samples = equally_spaced(curve)
        arc_length = ((samples.length - 2) * 1.0) + samples.last[1]
        return unless arc_length.positive?

        samples.each_with_index do |(point, intensity), index|
          progress = [1.0, index / arc_length].min
          colour = colour_dct.map { continuous_idct(_1, 31 * progress) }
          sigma = continuous_idct(sigma_dct, 31 * progress)
          draw_sample!(channels, point, intensity, colour, sigma)
        end
      end
      private_class_method :draw!

      def catmull_rom(control_points)
        return control_points if control_points.one?

        points = control_points.dup
        points.unshift(add(points[0], subtract(points[0], points[1])))
        points << add(points[-1], subtract(points[-1], points[-2]))
        result = []
        (points.length - 3).times do |start|
          p = points.slice(start, 4)
          result << p[1]
          distances = 3.times.map { |index| Math.sqrt(Math.hypot(*subtract(p[index + 1], p[index]))) }
          raise CorruptError, "identical spline control points" if distances.any?(&:zero?)

          times = [0.0]
          distances.each { times << (times.last + _1) }
          1.upto(15) do |step|
            time = distances[0] + (step.fdiv(16) * distances[1])
            a = 3.times.map do |index|
              add(p[index], scale(subtract(p[index + 1], p[index]), (time - times[index]) / distances[index]))
            end
            b = 2.times.map do |index|
              add(a[index], scale(subtract(a[index + 1], a[index]),
                                  (time - times[index]) / (distances[index] + distances[index + 1])))
            end
            result << add(b[0], scale(subtract(b[1], b[0]), (time - times[1]) / distances[1]))
          end
        end
        result << points[-2]
      end
      private_class_method :catmull_rom

      def equally_spaced(points)
        output = [[points.first, 1.0]]
        current = points.first
        next_index = 0
        loop do
          previous = current
          length = 0.0
          loop do
            if next_index == points.length
              output << [previous, length]
              return output
            end
            target = points[next_index]
            distance = Math.hypot(*subtract(target, previous))
            if length + distance >= 1.0
              current = add(previous, scale(subtract(target, previous), (1.0 - length) / distance))
              output << [current, 1.0]
              break
            end
            length += distance
            previous = target
            next_index += 1
          end
        end
      end
      private_class_method :equally_spaced

      def continuous_idct(coefficients, time)
        coefficients.each_with_index.sum do |value, index|
          SQRT_TWO * value * Math.cos((Math::PI / 32) * index * (time + 0.5))
        end
      end
      private_class_method :continuous_idct

      def draw_sample!(channels, point, intensity, colour, sigma)
        return unless sigma.finite? && !sigma.zero? && intensity.finite?

        max_colour = [0.01, *colour.map { (_1 * intensity).abs }].max
        distance = Math.sqrt(-2.0 * sigma * sigma * ((Math.log(0.1) * 5) - Math.log(max_colour)))
        return unless distance.finite?

        x0 = [0, (point[0] - distance).round].max
        x1 = [channels[0].width - 1, (point[0] + distance).round].min
        y0 = [0, (point[1] - distance).round].max
        y1 = [channels[0].height - 1, (point[1] + distance).round].min
        y0.upto(y1) do |y|
          x0.upto(x1) do |x|
            radius = Math.hypot(x - point[0], y - point[1])
            factor = Math.erf(((radius * 0.5) + 0.353553391) / sigma) -
                     Math.erf(((radius * 0.5) - 0.353553391) / sigma)
            local = 0.25 * sigma * intensity * factor * factor
            3.times { |channel| channels[channel][x, y] += colour[channel] * local }
          end
        end
      end
      private_class_method :draw_sample!

      def validate_position!(x, y)
        raise CorruptError, "spline coordinate is out of bounds" unless x.abs < (1 << 23) && y.abs < (1 << 23)
      end
      private_class_method :validate_position!

      def add(a, b) = [a[0] + b[0], a[1] + b[1]]
      def subtract(a, b) = [a[0] - b[0], a[1] - b[1]]
      def scale(point, value) = [point[0] * value, point[1] * value]
      private_class_method :add, :subtract, :scale
    end
  end
end
