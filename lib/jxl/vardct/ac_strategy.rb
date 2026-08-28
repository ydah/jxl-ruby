# frozen_string_literal: true

module JXL
  module VarDCT
    AC_STRATEGY_NAMES = %i[
      dct8x8 identity dct2x2 dct4x4 dct16x16 dct32x32 dct16x8 dct8x16 dct32x8 dct8x32 dct32x16 dct16x32
      dct4x8 dct8x4 afv0 afv1 afv2 afv3 dct64x64 dct64x32 dct32x64 dct128x128 dct128x64 dct64x128
      dct256x256 dct256x128 dct128x256
    ].freeze
    BLOCK_WIDTHS = [1, 1, 1, 1, 2, 4, 1, 2, 1, 4, 2, 4, 1, 1, 1, 1, 1, 1, 8, 4, 8, 16, 8, 16, 32, 16, 32].freeze
    BLOCK_HEIGHTS = [1, 1, 1, 1, 2, 4, 2, 1, 4, 1, 4, 2, 1, 1, 1, 1, 1, 1, 8, 8, 4, 16, 16, 8, 32, 32, 16].freeze
    STRATEGY_ORDERS = [0, 1, 1, 1, 2, 3, 4, 4, 5, 5, 6, 6, 1, 1, 1, 1, 1, 1, 7, 8, 8, 9, 10, 10, 11, 12, 12].freeze

    AcStrategy = Data.define(:id, :name, :blocks_x, :blocks_y) do
      def self.[](id)
        raise CorruptError, "invalid AC strategy" unless id.between?(0, AC_STRATEGY_NAMES.length - 1)

        new(id:, name: AC_STRATEGY_NAMES[id], blocks_x: BLOCK_WIDTHS[id], blocks_y: BLOCK_HEIGHTS[id])
      end

      def width = blocks_x * 8
      def height = blocks_y * 8
      def coefficient_count = width * height
      def order = STRATEGY_ORDERS[id]
      def log2_blocks = (blocks_x * blocks_y).bit_length - 1

      def natural_order
        columns, rows = [blocks_x, blocks_y].minmax.reverse
        ratio = columns / rows
        ratio_mask = ratio - 1
        ratio_shift = ratio.bit_length - 1
        result = Array.new(coefficient_count)
        current = columns * rows
        (0...(columns * 8)).each do |diagonal|
          0.upto(diagonal) do |j|
            x, y = diagonal.odd? ? [diagonal - j, j] : [j, diagonal - j]
            next unless y.nobits?(ratio_mask)

            y >>= ratio_shift
            value = if x < columns && y < rows
                      (y * columns) + x
                    else
                      current.tap { current += 1 }
                    end
            result[value] = (y * columns * 8) + x
          end
        end
        ((columns * 8) - 1).downto(1) do |ip|
          diagonal = ip - 1
          0.upto(diagonal) do |j|
            x = (columns * 8) - 1 - (diagonal - j)
            y = (columns * 8) - 1 - j
            x, y = y, x if diagonal.odd?
            next unless y.nobits?(ratio_mask)

            y >>= ratio_shift
            result[current] = (y * columns * 8) + x
            current += 1
          end
        end
        result
      end
    end
  end
end
