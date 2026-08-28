# frozen_string_literal: true

module JXL
  module Bit
    class Writer
      attr_reader :bits_written

      def initialize
        @bytes = +"".b
        @buffer = 0
        @count = 0
        @bits_written = 0
      end

      def write(count, value)
        raise ArgumentError, "invalid bit count" unless count.between?(0, 64)
        raise ArgumentError, "value does not fit" if value.negative? || value.bit_length > count

        @buffer |= value << @count
        @count += count
        @bits_written += count
        flush_bytes
        self
      end

      def align
        write((-@count) & 7, 0)
      end

      def bytes
        align
        @bytes.dup
      end

      private

      def flush_bytes
        while @count >= 8
          @bytes << (@buffer & 0xFF)
          @buffer >>= 8
          @count -= 8
        end
      end
    end
  end
end
