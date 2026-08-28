# frozen_string_literal: true

module JXL
  module VarDCT
    DEFAULT_BLOCK_CONTEXT_MAP = [
      0, 1, 2, 2, 3, 3, 4, 5, 6, 6, 6, 6, 6,
      7, 8, 9, 9, 10, 11, 12, 13, 14, 14, 14, 14, 14,
      7, 8, 9, 9, 10, 11, 12, 13, 14, 14, 14, 14, 14
    ].freeze
    BLOCK_DC_DISTRIBUTION = [Bit::Field.bits(4), Bit::Field.bits_offset(8, 16),
                             Bit::Field.bits_offset(16, 272), Bit::Field.bits_offset(32, 65_808)].freeze
    BLOCK_QF_DISTRIBUTION = [Bit::Field.bits(2), Bit::Field.bits_offset(3, 4),
                             Bit::Field.bits_offset(5, 12), Bit::Field.bits_offset(8, 44)].freeze

    BlockContextMap = Data.define(:dc_thresholds, :qf_thresholds, :context_map,
                                  :num_contexts, :num_dc_contexts) do
      def self.read(reader)
        return defaults if Bit::Field.read_bool(reader)

        dc = Array.new(3) do
          Array.new(reader.read(4)) { Num.unpack_signed(Bit::Field.u32(reader, *BLOCK_DC_DISTRIBUTION)) }
        end
        num_dc = dc.reduce(1) { |total, thresholds| total * (thresholds.length + 1) }
        qf = Array.new(reader.read(4)) { Bit::Field.u32(reader, *BLOCK_QF_DISTRIBUTION) + 1 }
        raise CorruptError, "block context map is too large" if num_dc * (qf.length + 1) > 64

        read_map(reader, dc, qf, num_dc)
      end

      def self.defaults
        new(dc_thresholds: Array.new(3) { [] }, qf_thresholds: [], context_map: DEFAULT_BLOCK_CONTEXT_MAP,
            num_contexts: 15, num_dc_contexts: 1)
      end

      def self.read_map(reader, dc, qf, num_dc)
        map = Entropy::Decoder.decode_context_map(reader, 3 * 13 * num_dc * (qf.length + 1))
        raise CorruptError, "too many block contexts" if map.max >= 16

        new(dc_thresholds: dc, qf_thresholds: qf, context_map: map,
            num_contexts: map.max + 1, num_dc_contexts: num_dc)
      end
      private_class_method :read_map

      def context(dc_index, quant, order, channel)
        quant_index = qf_thresholds.count { quant > _1 }
        index = ((channel < 2 ? channel ^ 1 : 2) * 13) + order
        context_map.fetch((((index * (qf_thresholds.length + 1)) + quant_index) * num_dc_contexts) + dc_index)
      end

      def nonzero_context(nonzeros, block_context)
        nonzeros = 64 if nonzeros >= 64
        bucket = nonzeros < 8 ? nonzeros : 4 + (nonzeros / 2)
        (bucket * num_contexts) + block_context
      end

      def coefficient_context_offset(block_context)
        (num_contexts * 37) + (458 * block_context)
      end

      def ac_context_count = num_contexts * (37 + 458)
    end
  end
end
