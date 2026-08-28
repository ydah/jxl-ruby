# frozen_string_literal: true

module JXL
  module Bit
    module Field
      Distribution = Data.define(:bits, :offset, :value)

      module_function

      def val(value) = Distribution.new(bits: nil, offset: nil, value:)
      def bits(count) = bits_offset(count, 0)
      def bits_offset(count, offset) = Distribution.new(bits: count, offset:, value: nil)

      def u32(reader, *distributions)
        raise ArgumentError, "U32 requires four distributions" unless distributions.length == 4

        distribution = distributions.fetch(reader.read(2))
        return distribution.value unless distribution.value.nil?

        reader.read(distribution.bits) + distribution.offset
      end

      def write_u32(writer, value, *distributions)
        raise ArgumentError, "U32 requires four distributions" unless distributions.length == 4

        selector = distributions.index do |distribution|
          distribution.value == value || (distribution.bits && value >= distribution.offset &&
                                           (value - distribution.offset).bit_length <= distribution.bits)
        end
        raise ArgumentError, "value is not representable by U32" unless selector

        distribution = distributions[selector]
        writer.write(2, selector)
        writer.write(distribution.bits, value - distribution.offset) if distribution.bits
        writer
      end

      def u64(reader)
        case reader.read(2)
        when 0 then 0
        when 1 then reader.read(4) + 1
        when 2 then reader.read(8) + 17
        else read_large_u64(reader)
        end
      end

      def write_u64(writer, value)
        case value
        when 0 then writer.write(2, 0)
        when 1..16 then writer.write(2, 1).write(4, value - 1)
        when 17..272 then writer.write(2, 2).write(8, value - 17)
        else write_large_u64(writer, value)
        end
      end

      def write_large_u64(writer, value)
        raise ArgumentError, "U64 is out of range" unless value.between?(0, (1 << 64) - 1)

        writer.write(2, 3).write(12, value & 0xFFF)
        shift = 12
        loop do
          bits = shift == 60 ? 4 : 8
          more = (value >> shift).positive?
          writer.write(1, more ? 1 : 0)
          break unless more

          writer.write(bits, (value >> shift) & ((1 << bits) - 1))
          break if shift == 60

          shift += 8
        end
        writer
      end
      private_class_method :write_large_u64

      def f16(reader)
        bits = reader.read(16)
        sign = bits[15].zero? ? 1.0 : -1.0
        exponent = (bits >> 10) & 0x1F
        mantissa = bits & 0x3FF
        raise FormatError, "F16 infinity or NaN" if exponent == 0x1F

        magnitude = if exponent.zero?
                      mantissa * (2.0**-24)
                    else
                      (1024 + mantissa) * (2.0**(exponent - 25))
                    end
        sign * magnitude
      end

      def enum(reader) = u32(reader, val(0), val(1), bits_offset(4, 2), bits_offset(6, 18))
      def read_bool(reader) = !reader.read(1).zero?

      def string(reader)
        length = u32(reader, val(0), bits(4), bits_offset(5, 16), bits_offset(10, 48))
        Array.new(length) { reader.read(8) }.pack("C*").force_encoding(Encoding::UTF_8)
      end

      def skip_extensions(reader)
        extensions = u64(reader)
        lengths = []
        bit = 0
        until extensions.zero?
          lengths << u64(reader) unless extensions[bit].zero?
          extensions &= ~(1 << bit)
          bit += 1
        end
        reader.skip(lengths.sum)
      end

      def read_large_u64(reader)
        value = reader.read(12)
        shift = 12
        until reader.read(1).zero?
          bit_count = shift == 60 ? 4 : 8
          value |= reader.read(bit_count) << shift
          break if shift == 60

          shift += 8
        end
        value
      end
      private_class_method :read_large_u64
    end
  end
end
