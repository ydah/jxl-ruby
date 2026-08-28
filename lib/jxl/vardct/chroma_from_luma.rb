# frozen_string_literal: true

module JXL
  module VarDCT
    CFL_FACTOR_DISTRIBUTION = [Bit::Field.val(84), Bit::Field.val(256),
                               Bit::Field.bits_offset(8, 2), Bit::Field.bits_offset(16, 258)].freeze

    ChromaFromLuma = Data.define(:color_factor, :base_x, :base_b, :dc_x, :dc_b) do
      def self.read_dc(reader)
        return new(color_factor: 84, base_x: 0.0, base_b: 1.0, dc_x: 0, dc_b: 0) if Bit::Field.read_bool(reader)

        factor = Bit::Field.u32(reader, *CFL_FACTOR_DISTRIBUTION)
        raise CorruptError, "zero chroma correlation factor" if factor.zero?

        base_x = Bit::Field.f16(reader)
        base_b = Bit::Field.f16(reader)
        raise CorruptError, "chroma correlation is out of range" if base_x.abs > 4.0 || base_b.abs > 4.0

        new(color_factor: factor, base_x:, base_b:, dc_x: reader.read(8) - 128, dc_b: reader.read(8) - 128)
      end

      def dc_factors = [base_x + dc_x.fdiv(color_factor), 0.0, base_b + dc_b.fdiv(color_factor)]
      def x_ratio(factor) = base_x + factor.fdiv(color_factor)
      def b_ratio(factor) = base_b + factor.fdiv(color_factor)
    end
  end
end
