# frozen_string_literal: true

module JXL
  module Entropy
    class Encoder
      def initialize(values)
        @config = HybridUint.new(split_exponent: 0, msb_in_token: 0, lsb_in_token: 0)
        @symbols = encode(values)
        @alphabet_size = alphabet_size
      end

      def write_header(writer, context_count: 1)
        writer.write(1, 0) # no LZ77
        writer.write(1, 1).write(2, 0) if context_count > 1 # one histogram for every context
        writer.write(1, 1) # prefix coding
        writer.write(4, 0) # HybridUint split exponent 0
        write_varlen16(writer, @alphabet_size - 1)
        write_uniform_prefix_code(writer) if @alphabet_size > 1
        writer
      end

      def write_symbols(writer, values = nil)
        return writer if @alphabet_size == 1

        width = @alphabet_size.bit_length - 1
        (values ? encode(values) : @symbols).each do |token, extra_count, extra_bits|
          raise ArgumentError, "symbol exceeds entropy alphabet" if token >= @alphabet_size

          writer.write(width, reverse_bits(token, width))
          writer.write(extra_count, extra_bits)
        end
        writer
      end

      def write(writer, context_count: 1)
        write_header(writer, context_count:)
        write_symbols(writer)
      end

      private

      def alphabet_size
        maximum = @symbols.map(&:first).max || 0
        maximum.zero? ? 1 : 1 << maximum.bit_length
      end

      def encode(values) = values.map { @config.encode(_1) }

      def write_varlen16(writer, value)
        return writer.write(1, 0) if value.zero?

        width = value.bit_length - 1
        writer.write(1, 1).write(4, width).write(width, value - (1 << width))
      end

      def write_uniform_prefix_code(writer)
        length = @alphabet_size.bit_length - 1
        writer.write(2, 0)
        PrefixCode::CODE_LENGTH_ORDER.each do |symbol|
          symbol == length ? writer.write(4, 7) : writer.write(2, 0)
        end
      end

      def reverse_bits(value, width)
        width.times.reduce(0) { |result, bit| (result << 1) | value[bit] }
      end
    end
  end
end
