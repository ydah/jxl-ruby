# frozen_string_literal: true

module JXL
  class Plane
    attr_reader :width, :height, :data

    def initialize(width, height, fill = 0)
      unless valid_dimension?(width) && valid_dimension?(height)
        raise ArgumentError, "dimensions must be non-negative integers"
      end

      @width = width
      @height = height
      @data = Array.new(width * height, fill)
    end

    def [](x, y) = @data.fetch(index(x, y))

    def []=(x, y, value)
      @data[index(x, y)] = value
    end

    def raw = @data

    private

    def valid_dimension?(value) = value.is_a?(Integer) && !value.negative?

    def index(x, y)
      raise IndexError, "pixel outside plane" unless x.between?(0, @width - 1) && y.between?(0, @height - 1)

      (y * @width) + x
    end
  end
end
