# frozen_string_literal: true

module JXL
  module DCT
    module_function

    SQRT2 = Math.sqrt(2.0)

    def inverse_matrix(size)
      @inverse_matrices ||= {}
      @inverse_matrices[size] ||= Array.new(size) do |x|
        Array.new(size) do |frequency|
          frequency.zero? ? 1.0 : SQRT2 * Math.cos(((x + 0.5) * frequency * Math::PI) / size)
        end.freeze
      end.freeze
    end

    def forward_matrix(size)
      @forward_matrices ||= {}
      @forward_matrices[size] ||= inverse_matrix(size).transpose.map { |row| row.map { _1 / size }.freeze }.freeze
    end

    def idct1d(coefficients)
      multiply(inverse_matrix(coefficients.length), coefficients)
    end

    def dct1d(samples)
      multiply(forward_matrix(samples.length), samples)
    end

    def idct2d(coefficients, width, height)
      transform2d(coefficients, width, height, inverse_matrix(width), inverse_matrix(height))
    end

    def dct2d(samples, width, height)
      transform2d(samples, width, height, forward_matrix(width), forward_matrix(height))
    end

    def resample_scale(from, to, frequency)
      raise ArgumentError, "invalid DCT resampling ratio" unless to == from * 8

      scale = 1.0
      size = to
      while size > from
        scale /= Math.cos((frequency * Math::PI) / (2 * size))
        size /= 2
      end
      scale
    end

    def transform2d(values, width, height, horizontal, vertical) # rubocop:disable Metrics/AbcSize
      raise ArgumentError, "block dimensions do not match" unless values.length == width * height

      rows = Array.new(values.length)
      height.times do |y|
        width.times do |x|
          row = horizontal[x]
          sum = 0.0
          width.times { |frequency| sum += row[frequency] * values[(y * width) + frequency] }
          rows[(y * width) + x] = sum
        end
      end
      columns = Array.new(values.length)
      height.times do |y|
        width.times do |x|
          row = vertical[y]
          sum = 0.0
          height.times { |frequency| sum += row[frequency] * rows[(frequency * width) + x] }
          columns[(y * width) + x] = sum
        end
      end
      columns
    end
    private_class_method :transform2d

    def multiply(matrix, vector)
      matrix.map { |row| row.each_with_index.sum { |value, i| value * vector[i] } }
    end
    private_class_method :multiply
  end
end
