# frozen_string_literal: true

module JXL
  module Entropy
    module Permutation
      module_function

      def read(reader, size, skip: 0)
        raise ResourceLimitError, "permutation is too large" unless size.between?(1, 65_536)

        decoder = Decoder.read(reader, 8)
        permutation = read_with_decoder(decoder, size, skip:)
        decoder.final_state!
        permutation
      end

      def read_with_decoder(decoder, size, skip: 0)
        end_position = decoder.read_uint(context(size)) + skip
        raise CorruptError, "invalid permutation size" if end_position > size

        code = Array.new(size, 0)
        previous = 0
        skip.upto(end_position - 1) do |index|
          code[index] = decoder.read_uint(context(previous))
          previous = code[index]
          raise CorruptError, "invalid Lehmer code" if code[index] >= size - index
        end
        decode_lehmer(code)
      end

      def context(value)
        [value.bit_length, 7].min
      end

      def decode_lehmer(code) # rubocop:disable Metrics/AbcSize
        size = code.length
        log_size = Num.ceil_log2(size)
        padded_size = 1 << log_size
        tree = Array.new(padded_size) { |index| (index + 1) & -(index + 1) }
        code.each_with_index.map do |rank0, index|
          raise CorruptError, "invalid Lehmer code" if rank0 + index >= size

          rank = rank0 + 1
          bit = padded_size
          position = 0
          (log_size + 1).times do
            candidate = position + bit
            bit >>= 1
            next unless tree[candidate - 1] < rank

            position = candidate
            rank -= tree[candidate - 1]
          end
          update = position + 1
          while update <= padded_size
            tree[update - 1] -= 1
            update += update & -update
          end
          position
        end
      end
    end
  end
end
