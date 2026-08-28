# frozen_string_literal: true

module JXL
  module Entropy
    module ICCStream
      module_function

      def read(reader, max_size: 64 * 1024 * 1024)
        size = Bit::Field.u64(reader)
        raise ResourceLimitError, "compressed ICC profile is too large" if size > max_size

        decoder = Decoder.read(reader, 41)
        bytes = []
        size.times do |index|
          previous = index.positive? ? bytes[index - 1] : 0
          previous2 = index > 1 ? bytes[index - 2] : 0
          value = decoder.read_uint(context(index, previous, previous2))
          raise CorruptError, "ICC byte is out of range" unless value.between?(0, 255)

          bytes << value
        end
        decoder.final_state!
        bytes.pack("C*")
      end

      def context(index, previous, previous2)
        return 0 if index <= 128

        1 + byte_kind1(previous) + (byte_kind2(previous2) * 8)
      end

      def byte_kind1(byte) # rubocop:disable Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity
        return 0 if byte.between?("a".ord, "z".ord) || byte.between?("A".ord, "Z".ord)
        return 1 if byte.between?("0".ord, "9".ord) || [".".ord, ",".ord].include?(byte)
        return 2 if byte.zero?
        return 3 if byte == 1
        return 4 if byte < 16
        return 6 if byte == 255
        return 5 if byte > 240

        7
      end
      private_class_method :byte_kind1

      def byte_kind2(byte)
        return 0 if byte.between?("a".ord, "z".ord) || byte.between?("A".ord, "Z".ord)
        return 1 if byte.between?("0".ord, "9".ord) || [".".ord, ",".ord].include?(byte)
        return 2 if byte < 16
        return 3 if byte > 240

        4
      end
      private_class_method :byte_kind2
    end
  end
end
