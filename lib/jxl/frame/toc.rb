# frozen_string_literal: true

module JXL
  module Frame
    TOC_DISTRIBUTIONS = [Bit::Field.bits(10), Bit::Field.bits_offset(14, 1024),
                         Bit::Field.bits_offset(22, 17_408), Bit::Field.bits_offset(30, 4_211_712)].freeze

    TOC = Data.define(:sizes, :offsets, :total_size) do
      def self.read(reader, count)
        raise ResourceLimitError, "too many TOC entries" unless count.between?(1, 65_536)
        raise UnsupportedFeatureError, "permuted TOC" if Bit::Field.read_bool(reader)

        reader.zero_pad_to_byte
        sizes = Array.new(count) { Bit::Field.u32(reader, *TOC_DISTRIBUTIONS) }
        reader.zero_pad_to_byte
        offset = 0
        offsets = sizes.map do |size|
          current = offset
          offset += size
          current
        end
        new(sizes:, offsets:, total_size: offset)
      end
    end
  end
end
