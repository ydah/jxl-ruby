# frozen_string_literal: true

module JXL
  module Entropy
    LZ77 = Data.define(:enabled, :min_symbol, :min_length, :length_config, :distance_context)

    class Decoder
      WINDOW_SIZE = 1 << 20
      SPECIAL_DISTANCES = [
        [0, 1], [1, 0], [1, 1], [-1, 1], [0, 2], [2, 0], [1, 2], [-1, 2],
        [2, 1], [-2, 1], [2, 2], [-2, 2], [0, 3], [3, 0], [1, 3], [-1, 3],
        [3, 1], [-3, 1], [2, 3], [-2, 3], [3, 2], [-3, 2], [0, 4], [4, 0],
        [1, 4], [-1, 4], [4, 1], [-4, 1], [3, 3], [-3, 3], [2, 4], [-2, 4],
        [4, 2], [-4, 2], [0, 5], [3, 4], [-3, 4], [4, 3], [-4, 3], [5, 0],
        [1, 5], [-1, 5], [5, 1], [-5, 1], [2, 5], [-2, 5], [5, 2], [-5, 2],
        [4, 4], [-4, 4], [3, 5], [-3, 5], [5, 3], [-5, 3], [0, 6], [6, 0],
        [1, 6], [-1, 6], [6, 1], [-6, 1], [2, 6], [-2, 6], [6, 2], [-6, 2],
        [4, 5], [-4, 5], [5, 4], [-5, 4], [3, 6], [-3, 6], [6, 3], [-6, 3],
        [0, 7], [7, 0], [1, 7], [-1, 7], [5, 5], [-5, 5], [7, 1], [-7, 1],
        [4, 6], [-4, 6], [6, 4], [-6, 4], [2, 7], [-2, 7], [7, 2], [-7, 2],
        [3, 7], [-3, 7], [7, 3], [-7, 3], [5, 6], [-5, 6], [6, 5], [-6, 5],
        [8, 0], [4, 7], [-4, 7], [7, 4], [-7, 4], [8, 1], [8, 2], [6, 6],
        [-6, 6], [8, 3], [5, 7], [-5, 7], [7, 5], [-7, 5], [8, 4], [6, 7],
        [-6, 7], [7, 6], [-7, 6], [8, 5], [7, 7], [-7, 7], [8, 6], [8, 7]
      ].freeze

      attr_reader :context_map

      def self.decode_context_map(reader, count) = read_context_map(reader, count)

      # rubocop:disable-next Metrics/CyclomaticComplexity
      def self.read(reader, context_count, disallow_lz77: false, distance_multiplier: 0, defer_state: false)
        raise ResourceLimitError, "too many entropy contexts" unless context_count.between?(1, 65_536)

        lz77 = read_lz77(reader)
        raise CorruptError, "LZ77 is not allowed here" if lz77.enabled && disallow_lz77

        context_count += 1 if lz77.enabled
        length_config = lz77.enabled ? HybridUint.read(reader, 8) : HybridUint.new
        context_map = context_count > 1 ? read_context_map(reader, context_count) : [0]
        histogram_count = context_map.max + 1
        prefix = !reader.read(1).zero?
        log_alphabet_size = prefix ? 15 : reader.read(2) + 5
        configs = Array.new(histogram_count) { HybridUint.read(reader, log_alphabet_size) }
        codes = read_codes(reader, histogram_count, log_alphabet_size, prefix)
        distance_context = context_map.last
        lz77 = lz77.with(length_config:, distance_context:)
        new(reader, context_map, configs, codes, prefix, lz77, distance_multiplier, defer_state)
      end

      # rubocop:disable-next Metrics/ParameterLists
      def initialize(reader, context_map, configs, codes, prefix, lz77, distance_multiplier, defer_state)
        @reader = reader
        @context_map = context_map
        @configs = configs
        @codes = codes
        @prefix = prefix
        @lz77 = lz77
        @default_distance_multiplier = distance_multiplier
        start unless defer_state
      end

      def start(distance_multiplier: @default_distance_multiplier)
        raise InternalError, "entropy decoder already started" if @started

        @state = @prefix ? 0x13_0000 : @reader.read(32)
        @special_distances = if distance_multiplier.zero?
                               []
                             else
                               SPECIAL_DISTANCES.map do |x, y|
                                 [x + (distance_multiplier * y), 1].max
                               end
                             end
        initialize_window if @lz77.enabled
        @started = true
        self
      end

      def fork(reader, distance_multiplier:)
        self.class.new(reader, @context_map, @configs, @codes, @prefix, @lz77, distance_multiplier, false)
      end

      def read_uint(context) # rubocop:disable Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity
        raise InternalError, "entropy decoder has not started" unless @started

        max_context = context_map.length - (@lz77.enabled ? 2 : 1)
        raise CorruptError, "invalid entropy context" unless context.between?(0, max_context)
        return copy_symbol(context) if @copy_remaining&.positive?

        histogram = context_map.fetch(context)
        token = read_symbol(histogram)
        Trace.token(histogram, token)
        if @lz77.enabled && token >= @lz77.min_symbol
          start_copy(token)
          return copy_symbol(context)
        end

        value = @configs.fetch(histogram).decode(token, @reader)
        store(value) if @lz77.enabled
        Trace.symbol(context, value)
        value
      end

      def final_state!
        raise CorruptError, "invalid ANS final state (#{@state})" unless @state == 0x13_0000

        true
      end

      def self.read_context_map(reader, count) # rubocop:disable Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity
        map = Array.new(count, 0)
        if reader.read(1).zero?
          use_mtf = !reader.read(1).zero?
          nested = read(reader, 1, disallow_lz77: count <= 2)
          map.map! { nested.read_uint(0) }
          nested.final_state!
          inverse_mtf!(map) if use_mtf
        else
          bits = reader.read(2)
          map.map! { reader.read(bits) } unless bits.zero?
        end
        raise CorruptError, "context map has too many clusters" if map.max >= 256

        expected = (0..map.max).to_a
        raise CorruptError, "incomplete context map" unless map.uniq.sort == expected

        map
      end
      private_class_method :read_context_map

      def self.inverse_mtf!(map)
        values = (0..255).to_a
        map.map! do |index|
          raise CorruptError, "invalid move-to-front index" if index >= values.length

          value = values.delete_at(index)
          values.unshift(value)
          value
        end
      end
      private_class_method :inverse_mtf!

      def self.read_lz77(reader)
        enabled = !reader.read(1).zero?
        unless enabled
          return LZ77.new(enabled: false, min_symbol: 0, min_length: 0, length_config: nil,
                          distance_context: nil)
        end

        min_symbol = Bit::Field.u32(reader, Bit::Field.val(224), Bit::Field.val(512), Bit::Field.val(4096),
                                    Bit::Field.bits_offset(15, 8))
        min_length = Bit::Field.u32(reader, Bit::Field.val(3), Bit::Field.val(4),
                                    Bit::Field.bits_offset(2, 5), Bit::Field.bits_offset(8, 9))
        LZ77.new(enabled: true, min_symbol:, min_length:, length_config: nil, distance_context: nil)
      end
      private_class_method :read_lz77

      def self.read_codes(reader, count, log_alphabet_size, prefix)
        if prefix
          sizes = Array.new(count) { varlen16(reader) + 1 }
          limit = 1 << log_alphabet_size
          raise CorruptError, "prefix alphabet is too large" if sizes.any? { |size| size > limit }

          sizes.map { |size| size == 1 ? PrefixCode.constant(0) : PrefixCode.read(reader, size) }
        else
          Array.new(count) { AliasTable.new(Histogram.read(reader), log_alphabet_size) }
        end
      end
      private_class_method :read_codes

      def self.varlen16(reader)
        return 0 if reader.read(1).zero?

        bits = reader.read(4)
        bits.zero? ? 1 : reader.read(bits) + (1 << bits)
      end
      private_class_method :varlen16

      private

      def read_symbol(histogram)
        return @codes.fetch(histogram).read(@reader) if @prefix

        residue = @state & 4095
        symbol, offset, frequency = @codes.fetch(histogram).lookup(residue)
        @state = (frequency * (@state >> 12)) + offset
        @state = (@state << 16) | @reader.read(16) if @state < (1 << 16)
        symbol
      end

      def initialize_window
        @window = Array.new(WINDOW_SIZE, 0)
        @decoded = 0
        @copy_position = 0
        @copy_remaining = 0
      end

      def start_copy(token)
        @copy_remaining = @lz77.length_config.decode(token - @lz77.min_symbol, @reader) + @lz77.min_length
        distance_token = read_symbol(@lz77.distance_context)
        distance = @configs.fetch(@lz77.distance_context).decode(distance_token, @reader)
        distance = if distance < @special_distances.length
                     @special_distances[distance]
                   else
                     distance + 1 - @special_distances.length
                   end
        distance = [distance, @decoded, WINDOW_SIZE].min
        @copy_position = @decoded - distance
      end

      def copy_symbol(context)
        value = @window[@copy_position & (WINDOW_SIZE - 1)]
        @copy_position += 1
        @copy_remaining -= 1
        store(value)
        Trace.symbol(context, value)
        value
      end

      def store(value)
        @window[@decoded & (WINDOW_SIZE - 1)] = value
        @decoded += 1
      end
    end
  end
end
