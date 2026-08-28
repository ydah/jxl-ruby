# frozen_string_literal: true

module JXL
  module VarDCT
    class Dequant
      DEFAULT_DC = [1.0 / 4096, 1.0 / 512, 1.0 / 256].freeze
      TABLE_WIDTHS = [1, 1, 1, 1, 2, 4, 1, 1, 2, 1, 1, 8, 4, 16, 8, 32, 16].freeze
      TABLE_HEIGHTS = [1, 1, 1, 1, 2, 4, 2, 4, 4, 1, 1, 8, 8, 16, 16, 32, 32].freeze
      STRATEGY_TABLE = [0, 1, 2, 3, 4, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 10, 10,
                        11, 12, 12, 13, 14, 14, 15, 16, 16].freeze
      TABLE_LENGTHS = TABLE_WIDTHS.zip(TABLE_HEIGHTS).map { |width, height| 3 * width * height * 64 }.freeze
      TABLE_OFFSETS = TABLE_LENGTHS.each_with_object([0]) do |length, offsets|
        offsets << (offsets.last + length)
      end.freeze
      TABLE_PATH = File.join(__dir__, "default_dequant.bin.z")

      attr_reader :dc

      def initialize(dc = DEFAULT_DC)
        @dc = dc
        @tables = nil
      end

      def self.read_dc(reader)
        return new if Bit::Field.read_bool(reader)

        dc = Array.new(3) { Bit::Field.f16(reader) / 128.0 }
        raise CorruptError, "invalid DC quantization" unless dc.all?(&:positive?)

        new(dc.freeze)
      end

      def matrix(strategy, channel)
        raise ArgumentError, "invalid dequant channel" unless channel.between?(0, 2)

        table = STRATEGY_TABLE.fetch(strategy.id)
        channel_length = TABLE_LENGTHS.fetch(table) / 3
        offset = TABLE_OFFSETS.fetch(table) + (channel * channel_length)
        (@tables || self.class.default_tables).slice(offset, channel_length)
      end

      def read_matrices!(reader, state:, metadata:, stream_base:)
        return self if Bit::Field.read_bool(reader)

        @tables = self.class.default_tables.dup
        TABLE_WIDTHS.each_index do |table|
          mode = reader.read(3)
          next if mode.zero?
          raise UnsupportedFeatureError, "parametric VarDCT quantization matrix" unless mode == 7

          denominator = Bit::Field.f16(reader)
          raise CorruptError, "invalid raw quantization denominator" unless denominator.positive?

          width = TABLE_WIDTHS[table] * 8
          height = TABLE_HEIGHTS[table] * 8
          result = Modular::Stream.decode(
            reader, Array.new(3) { [width, height] }, state:, stream_id: stream_base + table, metadata:
          )
          values = result.channels.flat_map(&:data)
          raise CorruptError, "invalid raw quantization matrix" unless values.all?(&:positive?)

          @tables[TABLE_OFFSETS[table], TABLE_LENGTHS[table]] = values.map { _1 * denominator }
        end
        self
      end

      def self.default_tables
        @default_tables ||= begin
          require "zlib"
          bytes = Zlib::Inflate.inflate(File.binread(TABLE_PATH))
          expected = TABLE_OFFSETS.last * 4
          raise InternalError, "invalid default dequant table data" unless bytes.bytesize == expected

          bytes.unpack("e*").freeze
        end
      end
    end
  end
end
