# frozen_string_literal: true

module JXL
  module Headers
    BitDepth = Data.define(:floating_point, :bits_per_sample, :exponent_bits) do
      def self.read(reader)
        floating_point = Bit::Field.read_bool(reader)
        bits_per_sample = if floating_point
                            Bit::Field.u32(reader, Bit::Field.val(32), Bit::Field.val(16),
                                           Bit::Field.val(24), Bit::Field.bits_offset(6, 1))
                          else
                            Bit::Field.u32(reader, Bit::Field.val(8), Bit::Field.val(10),
                                           Bit::Field.val(12), Bit::Field.bits_offset(6, 1))
                          end
        exponent_bits = floating_point ? reader.read(4) + 1 : 0
        validate!(floating_point, bits_per_sample, exponent_bits)
        new(floating_point:, bits_per_sample:, exponent_bits:)
      end

      def self.validate!(floating_point, bits, exponent)
        if floating_point
          mantissa = bits - exponent - 1
          raise CorruptError, "invalid floating-point bit depth" unless exponent.between?(2,
                                                                                          8) && mantissa.between?(2, 23)
        elsif bits > 31
          raise CorruptError, "invalid integer bit depth"
        end
      end
      private_class_method :validate!
    end
  end
end
