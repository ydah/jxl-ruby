# frozen_string_literal: true

module JXL
  module VarDCT
    QUANTIZER_SCALE_DENOMINATOR = 1 << 16
    QUANTIZER_SCALE_DISTRIBUTION = [Bit::Field.bits_offset(11, 1), Bit::Field.bits_offset(11, 2049),
                                    Bit::Field.bits_offset(12, 4097), Bit::Field.bits_offset(16, 8193)].freeze
    QUANTIZER_DC_DISTRIBUTION = [Bit::Field.val(16), Bit::Field.bits_offset(5, 1),
                                 Bit::Field.bits_offset(8, 1), Bit::Field.bits_offset(16, 1)].freeze

    Quantizer = Data.define(:global_scale, :quant_dc) do
      def self.read(reader)
        new(global_scale: Bit::Field.u32(reader, *QUANTIZER_SCALE_DISTRIBUTION),
            quant_dc: Bit::Field.u32(reader, *QUANTIZER_DC_DISTRIBUTION))
      end

      def scale = global_scale.fdiv(QUANTIZER_SCALE_DENOMINATOR)
      def inverse_global_scale = QUANTIZER_SCALE_DENOMINATOR.fdiv(global_scale)
      def inverse_dc = inverse_global_scale / quant_dc
      def inverse_ac(quant) = inverse_global_scale / quant

      def dc_steps(dequant)
        dequant.dc.map { |value| inverse_dc * value }
      end
    end
  end
end
