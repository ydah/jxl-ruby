# frozen_string_literal: true

module JXL
  module Entropy
    class PrefixCode
      MAX_BITS = 15
      CODE_LENGTH_ORDER = [1, 2, 3, 4, 0, 5, 17, 6, 16, 7, 8, 9, 10, 11, 12, 13, 14, 15].freeze
      CODE_LENGTH_TABLE = [[2, 0], [2, 4], [2, 3], [3, 2],
                           [2, 0], [2, 4], [2, 3], [4, 1],
                           [2, 0], [2, 4], [2, 3], [3, 2],
                           [2, 0], [2, 4], [2, 3], [4, 5]].freeze

      def initialize(codes, constant = nil)
        @codes = codes
        @constant = constant
      end

      def self.constant(symbol) = new({}, symbol)

      def read(reader)
        return @constant unless @constant.nil?

        key = 0
        1.upto(MAX_BITS) do |length|
          key |= reader.read(1) << (length - 1)
          symbol = @codes[length]&.[](key)
          return symbol unless symbol.nil?
        end
        raise CorruptError, "invalid prefix code"
      end

      def self.read(reader, alphabet_size)
        raise CorruptError, "invalid prefix alphabet" unless alphabet_size.between?(1, 1 << MAX_BITS)

        simple_or_skip = reader.read(2)
        return read_simple(reader, alphabet_size) if simple_or_skip == 1

        lengths = read_complex_lengths(reader, alphabet_size, simple_or_skip)
        from_code_lengths(lengths)
      end

      def self.from_code_lengths(lengths) # rubocop:disable Metrics/AbcSize
        symbols = lengths.each_index.select { |symbol| lengths[symbol].positive? }
        raise CorruptError, "empty prefix code" if symbols.empty?
        return new({}, symbols.first) if symbols.one?

        counts = lengths.tally
        space = 1 << MAX_BITS
        1.upto(MAX_BITS) { |length| space -= counts.fetch(length, 0) << (MAX_BITS - length) }
        raise CorruptError, "incomplete prefix code" unless space.zero?

        codes = Array.new(MAX_BITS + 1) { {} }
        key = 0
        1.upto(MAX_BITS) do |length|
          symbols.select { |symbol| lengths[symbol] == length }.each do |symbol|
            codes[length][key] = symbol
            key = next_key(key, length)
          end
        end
        new(codes)
      end

      def self.read_simple(reader, alphabet_size)
        bit_count = (alphabet_size - 1).bit_length
        count = reader.read(2) + 1
        symbols = Array.new(count) { reader.read(bit_count) }
        raise CorruptError, "invalid simple prefix symbol" if symbols.any? { |symbol| symbol >= alphabet_size }
        raise CorruptError, "duplicate simple prefix symbol" unless symbols.uniq.length == symbols.length

        shape = count == 4 && !reader.read(1).zero?
        simple_codes(symbols, shape)
      end
      private_class_method :read_simple

      def self.simple_codes(symbols, alternate_shape)
        case symbols.length
        when 1 then new({}, symbols[0])
        when 2 then from_code_lengths_for(symbols.sort, [1, 1])
        when 3 then new([{}, { 0 => symbols[0] }, { 1 => [symbols[1], symbols[2]].min,
                                                    3 => [symbols[1], symbols[2]].max }])
        when 4
          alternate_shape ? simple_four_alternate(symbols) : from_code_lengths_for(symbols.sort, [2, 2, 2, 2])
        else
          raise InternalError, "invalid simple prefix code"
        end
      end
      private_class_method :simple_codes

      def self.simple_four_alternate(symbols)
        tail = symbols.drop(2).sort
        new([{}, { 0 => symbols[0] }, { 1 => symbols[1] }, { 3 => tail[0], 7 => tail[1] }])
      end
      private_class_method :simple_four_alternate

      def self.from_code_lengths_for(symbols, lengths)
        full = Array.new(symbols.max + 1, 0)
        symbols.zip(lengths) { |symbol, length| full[symbol] = length }
        from_code_lengths(full)
      end
      private_class_method :from_code_lengths_for

      def self.read_complex_lengths(reader, alphabet_size, skip)
        code_length_lengths = Array.new(18, 0)
        space = 32
        nonzero = 0
        skip.upto(17) do |index|
          break unless space.positive?

          bits, value = CODE_LENGTH_TABLE.fetch(reader.peek(4))
          reader.skip(bits)
          code_length_lengths[CODE_LENGTH_ORDER[index]] = value
          next if value.zero?

          space -= 32 >> value
          nonzero += 1
        end
        raise CorruptError, "invalid prefix code-length code" unless nonzero == 1 || space.zero?

        read_symbol_lengths(reader, alphabet_size, from_code_lengths(code_length_lengths))
      end
      private_class_method :read_complex_lengths

      def self.read_symbol_lengths(reader, alphabet_size, code)
        lengths = Array.new(alphabet_size, 0)
        symbol = 0
        previous = 8
        repeat = 0
        repeated_length = 0
        space = 1 << MAX_BITS
        while symbol < alphabet_size && space.positive?
          length = code.read(reader)
          if length < 16
            repeat = 0
            lengths[symbol] = length
            symbol += 1
            unless length.zero?
              previous = length
              space -= 1 << (MAX_BITS - length)
            end
            next
          end

          repeated_length, repeat, symbol, space = repeat_lengths(
            reader, lengths, symbol, length, previous, repeated_length, repeat, space
          )
        end
        raise CorruptError, "incomplete prefix code lengths" unless space.zero?

        lengths
      end
      private_class_method :read_symbol_lengths

      def self.repeat_lengths(reader, lengths, symbol, code, previous, old_length, repeat, space) # rubocop:disable Metrics/ParameterLists
        extra_bits = code - 14
        new_length = code == 16 ? previous : 0
        repeat = 0 if old_length != new_length
        old_repeat = repeat
        repeat = ((repeat - 2) << extra_bits) if repeat.positive?
        repeat += reader.read(extra_bits) + 3
        count = repeat - old_repeat
        raise CorruptError, "prefix repeat exceeds alphabet" if symbol + count > lengths.length

        lengths.fill(new_length, symbol, count)
        space -= count << (MAX_BITS - new_length) unless new_length.zero?
        [new_length, repeat, symbol + count, space]
      end
      private_class_method :repeat_lengths

      def self.next_key(key, length)
        step = 1 << (length - 1)
        step >>= 1 while key.anybits?(step)
        (key & (step - 1)) + step
      end
      private_class_method :next_key
    end
  end
end
