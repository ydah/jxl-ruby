# frozen_string_literal: true

module JXL
  module Entropy
    module Histogram
      LOG_RANGE = 12
      RANGE = 1 << LOG_RANGE
      HUFFMAN_BLOCK = [[3, 10], [7, 12], [3, 7], [4, 3], [3, 6], [3, 8], [3, 9], [4, 5],
                       [3, 10], [4, 4], [3, 7], [4, 1], [3, 6], [3, 8], [3, 9], [4, 2]].freeze
      LOG_COUNT_HUFFMAN = [HUFFMAN_BLOCK,
                           HUFFMAN_BLOCK.dup.tap { |b| b[1] = [5, 0] },
                           HUFFMAN_BLOCK.dup.tap { |b| b[1] = [6, 11] },
                           HUFFMAN_BLOCK.dup.tap { |b| b[1] = [5, 0] },
                           HUFFMAN_BLOCK.dup.tap { |b| b[1] = [7, 13] },
                           HUFFMAN_BLOCK.dup.tap { |b| b[1] = [5, 0] },
                           HUFFMAN_BLOCK.dup.tap { |b| b[1] = [6, 11] },
                           HUFFMAN_BLOCK.dup.tap { |b| b[1] = [5, 0] }].flatten(1).freeze

      module_function

      def read(reader)
        return read_simple(reader) unless reader.read(1).zero?
        return flat(varlen8(reader) + 1) unless reader.read(1).zero?

        read_general(reader)
      end

      def read_simple(reader)
        symbols = Array.new(reader.read(1) + 1) { varlen8(reader) }
        raise CorruptError, "duplicate histogram symbol" unless symbols.uniq.length == symbols.length
        return Array.new(symbols.first + 1, 0).tap { |counts| counts[symbols.first] = RANGE } if symbols.one?

        counts = Array.new(symbols.max + 1, 0)
        counts[symbols[0]] = reader.read(LOG_RANGE)
        counts[symbols[1]] = RANGE - counts[symbols[0]]
        raise CorruptError, "empty histogram symbol" unless counts.all?(&:nonnegative?)

        counts
      end
      private_class_method :read_simple

      def flat(length)
        raise CorruptError, "histogram alphabet is too large" unless length.between?(1, RANGE)

        quotient, remainder = RANGE.divmod(length)
        Array.new(length) { |index| quotient + (index < remainder ? 1 : 0) }
      end

      def read_general(reader) # rubocop:disable Metrics/AbcSize
        shift = read_shift(reader)
        length = varlen8(reader) + 3
        counts = Array.new(length, 0)
        log_counts = Array.new(length, 0)
        same = Array.new(length, 0)
        omit_log = -1
        omit_position = -1
        index = 0
        while index < length
          bits, symbol = LOG_COUNT_HUFFMAN.fetch(reader.peek(7))
          reader.skip(bits)
          log_counts[index] = symbol - 1
          if log_counts[index] == LOG_RANGE
            run = varlen8(reader)
            same[index] = run + 5
            index += run + 4
            next
          end
          if log_counts[index] > omit_log
            omit_log = log_counts[index]
            omit_position = index
          end
          index += 1
        end
        if omit_position.negative? || (omit_position + 1 < length && log_counts[omit_position + 1] == LOG_RANGE)
          raise CorruptError, "invalid histogram"
        end

        fill_counts(reader, counts, log_counts, same, omit_position, shift)
      end
      private_class_method :read_general

      # rubocop:disable-next Metrics/AbcSize,Metrics/CyclomaticComplexity,Metrics/ParameterLists,Metrics/PerceivedComplexity
      def fill_counts(reader, counts, log_counts, same, omit_position, shift)
        total = 0
        previous = 0
        remaining = 0
        counts.each_index do |index|
          if same[index].positive?
            remaining = same[index] - 1
            previous = index.positive? ? counts[index - 1] : 0
          end
          if remaining.positive?
            counts[index] = previous
            remaining -= 1
          else
            code = log_counts[index]
            next if index == omit_position || code.negative?

            precision = population_precision(code, shift)
            counts[index] = (1 << code) + (reader.read(precision) << (code - precision))
          end
          total += counts[index]
        end
        counts[omit_position] = RANGE - total
        raise CorruptError, "histogram counts exceed range" unless counts[omit_position].positive?

        counts
      end
      private_class_method :fill_counts

      def read_shift(reader)
        log = 0
        log += 1 while log < 12 && !reader.read(1).zero?
        shift = (reader.read(log) | (1 << log)) - 1
        raise CorruptError, "invalid histogram shift" if shift > LOG_RANGE + 1

        shift
      end
      private_class_method :read_shift

      def population_precision(log_count, shift)
        [log_count, shift - ((LOG_RANGE - log_count) >> 1)].min.clamp(0, log_count)
      end
      private_class_method :population_precision

      def varlen8(reader)
        return 0 if reader.read(1).zero?

        bits = reader.read(3)
        bits.zero? ? 1 : reader.read(bits) + (1 << bits)
      end
      private_class_method :varlen8
    end

    AliasEntry = Data.define(:cutoff, :right_symbol, :right_offset, :left_frequency, :right_frequency)

    class AliasTable
      attr_reader :frequencies, :log_alphabet_size

      def initialize(distribution, log_alphabet_size)
        @frequencies = distribution.dup
        @log_alphabet_size = log_alphabet_size
        @entries = build(distribution.dup)
      end

      def lookup(value)
        index = value >> entry_log_size
        position = value & (entry_size - 1)
        entry = @entries.fetch(index)
        if position < entry.cutoff
          [index, position, entry.left_frequency]
        else
          [entry.right_symbol, position + entry.right_offset, entry.right_frequency]
        end
      end

      def entries = @entries.dup

      private

      def entry_log_size = Histogram::LOG_RANGE - log_alphabet_size
      def entry_size = 1 << entry_log_size

      # rubocop:disable-next Metrics/AbcSize,Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity
      def build(distribution)
        distribution.pop while distribution.last&.zero?
        distribution = [Histogram::RANGE] if distribution.empty?
        table_size = 1 << log_alphabet_size
        raise CorruptError, "ANS alphabet is too large" if distribution.length > table_size
        raise CorruptError, "ANS frequencies do not sum to 4096" unless distribution.sum == Histogram::RANGE

        single = distribution.index(Histogram::RANGE)
        if single
          return Array.new(table_size) do |index|
            AliasEntry.new(cutoff: 0, right_symbol: single, right_offset: entry_size * index,
                           left_frequency: 0, right_frequency: Histogram::RANGE)
          end
        end

        cutoffs = distribution + Array.new(table_size - distribution.length, 0)
        underfull = []
        overfull = []
        cutoffs.each_index do |index|
          (cutoffs[index] > entry_size ? overfull : underfull) << index unless cutoffs[index] == entry_size
        end
        right_symbols = Array.new(table_size)
        right_offsets = Array.new(table_size, 0)
        until overfull.empty?
          over = overfull.pop
          under = underfull.pop or raise CorruptError, "invalid ANS distribution"
          cutoffs[over] -= entry_size - cutoffs[under]
          right_symbols[under] = over
          right_offsets[under] = cutoffs[over]
          (cutoffs[over] > entry_size ? overfull : underfull) << over unless cutoffs[over] == entry_size
        end

        Array.new(table_size) do |index|
          if cutoffs[index] == entry_size
            right_symbols[index] = index
            cutoffs[index] = 0
          else
            right_offsets[index] -= cutoffs[index]
          end
          left = distribution.fetch(index, 0)
          right = distribution.fetch(right_symbols[index], 0)
          AliasEntry.new(cutoff: cutoffs[index], right_symbol: right_symbols[index],
                         right_offset: right_offsets[index], left_frequency: left, right_frequency: right)
        end
      end
    end
  end
end
