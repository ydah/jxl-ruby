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

    AcStrategy = Data.define(:id, :name, :blocks_x, :blocks_y) do
      def self.[](id)
        raise CorruptError, "invalid AC strategy" unless id.between?(0, AC_STRATEGY_NAMES.length - 1)

        new(id:, name: AC_STRATEGY_NAMES[id], blocks_x: BLOCK_WIDTHS[id], blocks_y: BLOCK_HEIGHTS[id])
      end

      def width = blocks_x * 8
      def height = blocks_y * 8
      def coefficient_count = width * height
    end
  end
end
