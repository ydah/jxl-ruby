# frozen_string_literal: true

module JXL
  module Color
    module Gamut
      WHITE_POINTS = { 1 => [0.3127, 0.3290], 10 => [1.0 / 3, 1.0 / 3], 11 => [0.314, 0.351] }.freeze
      PRIMARIES = ICCProfile::PRIMARIES
      BRADFORD = ICCProfile::BRADFORD
      BRADFORD_INVERSE = ICCProfile::BRADFORD_INVERSE

      module_function

      def to_srgb!(channels, encoding)
        return channels if encoding.colour_space == 1

        source_white = encoding.white_point == 2 ? encoding.white_point_xy : WHITE_POINTS.fetch(encoding.white_point)
        source_primaries = encoding.primaries == 2 ? encoding.primaries_xy : PRIMARIES.fetch(encoding.primaries)
        transform = multiply(inverse(rgb_to_xyz(PRIMARIES.fetch(1), WHITE_POINTS.fetch(1))),
                             multiply(adaptation(source_white, WHITE_POINTS.fetch(1)),
                                      rgb_to_xyz(source_primaries, source_white)))
        red, green, blue = channels.first(3).map(&:data)
        red.length.times do |index|
          values = [red[index], green[index], blue[index]]
          red[index] = transform[0].each_with_index.sum { |value, channel| value * values[channel] }
          green[index] = transform[1].each_with_index.sum { |value, channel| value * values[channel] }
          blue[index] = transform[2].each_with_index.sum { |value, channel| value * values[channel] }
        end
        channels
      end

      def rgb_to_xyz(primaries, white)
        matrix = [primaries.map { |x, y| x / y }, Array.new(3, 1.0),
                  primaries.map { |x, y| (1.0 - x - y) / y }]
        scales = multiply(inverse(matrix), xy_to_xyz(white))
        matrix.map { |row| row.each_with_index.map { |value, column| value * scales[column] } }
      end
      private_class_method :rgb_to_xyz

      def adaptation(source_white, target_white)
        source = multiply(BRADFORD, xy_to_xyz(source_white))
        target = multiply(BRADFORD, xy_to_xyz(target_white))
        diagonal = Array.new(3) { |y| Array.new(3) { |x| x == y ? target[y] / source[y] : 0.0 } }
        multiply(BRADFORD_INVERSE, multiply(diagonal, BRADFORD))
      end
      private_class_method :adaptation

      def xy_to_xyz(point)
        x, y = point
        [x / y, 1.0, (1.0 - x - y) / y]
      end
      private_class_method :xy_to_xyz

      def multiply(a, b)
        return a.map { |row| row.each_with_index.sum { |value, index| value * b[index] } } unless b.first.is_a?(Array)

        Array.new(a.length) do |y|
          Array.new(b.first.length) do |x|
            b.length.times.sum { |index| a[y][index] * b[index][x] }
          end
        end
      end
      private_class_method :multiply

      def inverse(matrix)
        a, b, c = matrix[0]
        d, e, f = matrix[1]
        g, h, i = matrix[2]
        determinant = (a * ((e * i) - (f * h))) - (b * ((d * i) - (f * g))) + (c * ((d * h) - (e * g)))
        raise CorruptError, "singular colour primary matrix" if determinant.zero?

        [[(e * i) - (f * h), (c * h) - (b * i), (b * f) - (c * e)],
         [(f * g) - (d * i), (a * i) - (c * g), (c * d) - (a * f)],
         [(d * h) - (e * g), (b * g) - (a * h), (a * e) - (b * d)]].map do |row|
          row.map { _1 / determinant }
        end
      end
      private_class_method :inverse
    end
  end
end
