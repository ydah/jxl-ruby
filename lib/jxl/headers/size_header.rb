# frozen_string_literal: true

module JXL
  module Headers
    SizeHeader = Data.define(:width, :height)

    class SizeHeader
      RATIOS = [[1, 1], [12, 10], [4, 3], [3, 2], [16, 9], [5, 4], [2, 1]].freeze
      DIMENSION = [Bit::Field.bits_offset(9, 1), Bit::Field.bits_offset(13, 1),
                   Bit::Field.bits_offset(18, 1), Bit::Field.bits_offset(30, 1)].freeze

      def self.read(reader, max_pixels: 100_000_000)
        small = Bit::Field.read_bool(reader)
        height = small ? (reader.read(5) + 1) * 8 : Bit::Field.u32(reader, *DIMENSION)
        ratio = reader.read(3)
        width = if ratio.zero?
                  small ? (reader.read(5) + 1) * 8 : Bit::Field.u32(reader, *DIMENSION)
                else
                  numerator, denominator = RATIOS.fetch(ratio - 1)
                  height * numerator / denominator
                end
        raise CorruptError, "empty JPEG XL image" unless width.positive? && height.positive?
        raise ResourceLimitError, "image exceeds pixel limit" if width * height > max_pixels

        new(width:, height:)
      end
    end
  end
end
