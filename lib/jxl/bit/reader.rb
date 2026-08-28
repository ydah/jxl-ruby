# frozen_string_literal: true

module JXL
  module Bit
    class Reader
      MAX_BITS = 56

      attr_reader :bits_read

      def initialize(data, position = 0)
        unless position.is_a?(Integer) && position.between?(0, data.bytesize)
          raise ArgumentError, "invalid byte position"
        end

        @data = data.b
        @byte_position = position
        @buffer = 0
        @buffered_bits = 0
        @bits_read = 0
        @overrun = false
      end

      def read(bits)
        raise ArgumentError, "bit count must be between 0 and #{MAX_BITS}" unless bits.between?(0, MAX_BITS)

        refill while @buffered_bits < bits
        value = @buffer & ((1 << bits) - 1)
        @buffer >>= bits
        @buffered_bits -= bits
        @bits_read += bits
        Trace.br(bits, value, @bits_read)
        value
      end

      def peek(bits)
        raise ArgumentError, "bit count must be between 0 and #{MAX_BITS}" unless bits.between?(0, MAX_BITS)

        refill while @buffered_bits < bits
        @buffer & ((1 << bits) - 1)
      end

      def skip(bits)
        while bits > MAX_BITS
          read(MAX_BITS)
          bits -= MAX_BITS
        end
        read(bits)
        nil
      end

      def zero_pad_to_byte
        padding = (-@bits_read) & 7
        raise CorruptError, "non-zero padding bits" unless read(padding).zero?
      end

      def byte_position = @bits_read.div(8)
      def overrun? = @overrun

      def close!
        raise TruncatedError, "bitstream ended early" if overrun?

        nil
      end

      private

      def refill
        if @byte_position < @data.bytesize
          @buffer |= @data.getbyte(@byte_position) << @buffered_bits
          @byte_position += 1
        else
          @overrun = true
        end
        @buffered_bits += 8
      end
    end
  end
end
