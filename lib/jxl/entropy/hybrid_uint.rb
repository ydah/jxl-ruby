# frozen_string_literal: true

module JXL
  module Entropy
    HybridUint = Data.define(:split_exponent, :msb_in_token, :lsb_in_token) do
      def initialize(split_exponent: 4, msb_in_token: 2, lsb_in_token: 0)
        unless split_exponent.between?(0, 15) && msb_in_token >= 0 && lsb_in_token >= 0 &&
               msb_in_token + lsb_in_token <= split_exponent
          raise CorruptError, "invalid hybrid integer configuration"
        end

        super
      end

      def split_token = 1 << split_exponent

      def decode(token, reader)
        return token if token < split_token

        token_bits = msb_in_token + lsb_in_token
        extra_bits = split_exponent - token_bits + ((token - split_token) >> token_bits)
        raise CorruptError, "hybrid integer is too large" if extra_bits > 29

        low = token & ((1 << lsb_in_token) - 1)
        token >>= lsb_in_token
        high = (1 << msb_in_token) | (token & ((1 << msb_in_token) - 1))
        (((high << extra_bits) | reader.read(extra_bits)) << lsb_in_token) | low
      end

      def encode(value) # rubocop:disable Metrics/AbcSize
        return [value, 0, 0] if value < split_token

        exponent = value.bit_length - 1
        mantissa = value - (1 << exponent)
        token = split_token + ((exponent - split_exponent) << (msb_in_token + lsb_in_token)) +
                ((mantissa >> (exponent - msb_in_token)) << lsb_in_token) +
                (mantissa & ((1 << lsb_in_token) - 1))
        bit_count = exponent - msb_in_token - lsb_in_token
        bits = (value >> lsb_in_token) & ((1 << bit_count) - 1)
        [token, bit_count, bits]
      end

      def self.read(reader, log_alphabet_size)
        split = reader.read(Num.ceil_log2(log_alphabet_size + 1))
        return new(split_exponent: split, msb_in_token: 0, lsb_in_token: 0) if split == log_alphabet_size

        msb = reader.read(Num.ceil_log2(split + 1))
        raise CorruptError, "invalid hybrid integer configuration" if msb > split

        lsb = reader.read(Num.ceil_log2(split - msb + 1))
        new(split_exponent: split, msb_in_token: msb, lsb_in_token: lsb)
      end
    end
  end
end
