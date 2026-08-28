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
      transform2d(coefficients, width, height, method(:idct1d))
    end

    def dct2d(samples, width, height)
      transform2d(samples, width, height, method(:dct1d))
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

    def transform2d(values, width, height, transform)
      raise ArgumentError, "block dimensions do not match" unless values.length == width * height

      rows = values.each_slice(width).flat_map { transform.call(_1) }
      columns = Array.new(values.length)
      width.times do |x|
        transform.call(Array.new(height) { |y| rows[(y * width) + x] }).each_with_index do |value, y|
          columns[(y * width) + x] = value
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
