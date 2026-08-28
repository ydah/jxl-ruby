# frozen_string_literal: true

module JXL
  module VarDCT
    ORDER_DISTRIBUTION = [Bit::Field.val(0x5F), Bit::Field.val(0x13),
                          Bit::Field.val(0), Bit::Field.bits(13)].freeze
    HFPass = Data.define(:orders, :entropy)
    HFGlobal = Data.define(:histogram_count, :passes) do
      def self.read(reader, frame, lf_global, lf_groups)
        raise UnsupportedFeatureError, "custom VarDCT quantization matrices" unless Bit::Field.read_bool(reader)

        group_count = Num.ceil_div(frame.encoded_width, 256) * Num.ceil_div(frame.encoded_height, 256)
        histogram_count = 1 + reader.read((group_count - 1).bit_length)
        used = lf_groups.flat_map(&:used_strategies).uniq
        passes = Array.new(frame.passes.count) do
          used_orders = Bit::Field.u32(reader, *ORDER_DISTRIBUTION)
          orders = CoeffOrder.read(reader, used_orders, used)
          contexts = histogram_count * lf_global.block_context_map.ac_context_count
          entropy = Entropy::Decoder.read(reader, contexts, defer_state: true)
          HFPass.new(orders:, entropy:)
        end
        new(histogram_count:, passes:)
      end
    end
  end
end
