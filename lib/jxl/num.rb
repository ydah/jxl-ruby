# frozen_string_literal: true

module JXL
  module Num
    module_function

    def cdiv(a, b)
      quotient = a.abs / b.abs
      a.negative? == b.negative? ? quotient : -quotient
    end

    def sar(value, bits) = value >> bits
    def clamp(value, low, high) = value.clamp(low, high)
    def u32(value) = value & 0xFFFF_FFFF

    def i32(value)
      value = u32(value)
      value >= 0x8000_0000 ? value - 0x1_0000_0000 : value
    end

    def f32(value) = [value].pack("f").unpack1("f")
    def unpack_signed(value) = (value >> 1) ^ -(value & 1)
    def pack_signed(value) = value.negative? ? ((-value << 1) - 1) : (value << 1)

    def ceil_log2(value)
      raise ArgumentError, "value must be positive" unless value.positive?

      (value - 1).bit_length
    end

    def ceil_div(value, divisor)
      raise ArgumentError, "divisor must be positive" unless divisor.positive?

      value.div(divisor) + (value.modulo(divisor).zero? ? 0 : 1)
    end
  end
end
