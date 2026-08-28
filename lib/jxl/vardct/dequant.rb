# frozen_string_literal: true

module JXL
  module VarDCT
    class Dequant # rubocop:disable Metrics/ClassLength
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

          values = if mode == 7
                     read_raw_matrix(reader, state, metadata, stream_base + table, table)
                   else
                     self.class.read_parametric_matrix(reader, mode, table)
                   end
          @tables[TABLE_OFFSETS[table], TABLE_LENGTHS[table]] = values
        end
        self
      end

      def read_raw_matrix(reader, state, metadata, stream_id, table)
        denominator = Bit::Field.f16(reader)
        raise CorruptError, "invalid raw quantization denominator" unless denominator.positive?

        width = TABLE_WIDTHS[table] * 8
        height = TABLE_HEIGHTS[table] * 8
        result = Modular::Stream.decode(
          reader, Array.new(3) { [width, height] }, state:, stream_id:, metadata:
        )
        values = result.channels.flat_map(&:data)
        raise CorruptError, "invalid raw quantization matrix" unless values.all?(&:positive?)

        values.map { _1 * denominator }
      end
      private :read_raw_matrix

      def self.read_parametric_matrix(reader, mode, table)
        raise CorruptError, "invalid parametric quantization mode" unless TABLE_LENGTHS[table] == 3 * 64 || mode == 6

        weights = case mode
                  when 1 then identity_weights(read_values(reader, 3, 3, scale: 64))
                  when 2 then dct2_weights(read_values(reader, 3, 6, scale: 64))
                  when 3 then read_dct4_weights(reader)
                  when 4 then dct4x8_weights(read_values(reader, 3, 1).flatten, read_dct_params(reader))
                  when 5 then read_afv_weights(reader)
                  when 6 then dct_weights(TABLE_WIDTHS[table] * 8, TABLE_HEIGHTS[table] * 8,
                                          read_dct_params(reader))
                  else raise CorruptError, "invalid parametric quantization mode"
                  end
        raise CorruptError, "invalid parametric quantization matrix" unless weights.all? { _1 >= 1e-8 && _1 < 1e8 }

        weights.map { 1.0 / _1 }
      end

      def self.read_values(reader, channels, count, scale: 1)
        Array.new(channels) do
          Array.new(count) do
            value = Bit::Field.f16(reader) * scale
            raise CorruptError, "quantization weight is too small" if value.abs < 1e-8

            value
          end
        end
      end
      private_class_method :read_values

      def self.read_dct_params(reader)
        count = reader.read(4) + 1
        bands = Array.new(3) do
          Array.new(count) { Bit::Field.f16(reader) }.tap do |values|
            raise CorruptError, "distance band seed is too small" if values.first < 1e-8

            values[0] *= 64.0
          end
        end
        [count, bands]
      end
      private_class_method :read_dct_params

      def self.identity_weights(values)
        values.flat_map do |base, axis, diagonal|
          Array.new(64, base).tap do |weights|
            weights[1] = weights[8] = axis
            weights[9] = diagonal
          end
        end
      end
      private_class_method :identity_weights

      def self.dct2_weights(values)
        values.flat_map do |channel|
          Array.new(64).tap do |weights|
            weights[0] = 1.0
            weights[1] = weights[8] = channel[0]
            weights[9] = channel[1]
            2.times do |y|
              2.times do |x|
                weights[(y * 8) + x + 2] = weights[((y + 2) * 8) + x] = channel[2]
                weights[((y + 2) * 8) + x + 2] = channel[3]
              end
            end
            4.times do |y|
              4.times do |x|
                weights[(y * 8) + x + 4] = weights[((y + 4) * 8) + x] = channel[4]
                weights[((y + 4) * 8) + x + 4] = channel[5]
              end
            end
          end
        end
      end
      private_class_method :dct2_weights

      def self.dct4_weights(params, multipliers)
        base = dct_weights(4, 4, params)
        3.times.flat_map do |channel|
          weights = Array.new(64) do |index|
            x = index % 8
            y = index / 8
            base[(channel * 16) + ((y / 2) * 4) + (x / 2)]
          end
          weights[1] /= multipliers[channel][0]
          weights[8] /= multipliers[channel][0]
          weights[9] /= multipliers[channel][1]
          weights
        end
      end
      private_class_method :dct4_weights

      def self.read_dct4_weights(reader)
        multipliers = read_values(reader, 3, 2)
        dct4_weights(read_dct_params(reader), multipliers)
      end
      private_class_method :read_dct4_weights

      def self.dct4x8_weights(multipliers, params)
        base = dct_weights(4, 8, params)
        3.times.flat_map do |channel|
          weights = Array.new(64) do |index|
            x = index % 8
            y = index / 8
            base[(channel * 32) + ((y / 2) * 8) + x]
          end
          weights[8] /= multipliers[channel]
          weights
        end
      end
      private_class_method :dct4x8_weights

      def self.read_afv_weights(reader)
        special = Array.new(3) do
          Array.new(9) { Bit::Field.f16(reader) }.tap do |values|
            6.times { |index| values[index] *= 64.0 }
          end
        end
        afv_weights(special, read_dct_params(reader), read_dct_params(reader))
      end
      private_class_method :read_afv_weights

      def self.afv_weights(special, params4x8, params4x4)
        frequencies = [0, 0, 0.8517778890324296, 5.37778436506804,
                       0, 0, 4.734747904497923, 5.449245381693219,
                       1.6598270267479331, 4, 7.275749096817861, 10.423227632456525,
                       2.662932286148962, 7.630657783650829, 8.962388608184032, 12.97166202570235]
        base4x8 = dct_weights(4, 8, params4x8)
        base4x4 = dct_weights(4, 4, params4x4)
        low = 0.8517778890324296
        high = 12.97166202570235 - low + 1e-6
        3.times.flat_map do |channel| # rubocop:disable Metrics/BlockLength
          controls = [special[channel][5]]
          3.times { |index| controls << (controls.last * multiplier(special[channel][index + 6])) }
          raise CorruptError, "invalid AFV distance bands" unless controls.all? { _1 >= 1e-8 }

          Array.new(64).tap do |weights|
            weights[0] = 1.0
            weights[8] = special[channel][0]
            weights[1] = special[channel][1]
            weights[16] = special[channel][2]
            weights[2] = special[channel][3]
            weights[18] = special[channel][4]
            4.times do |y|
              4.times do |x|
                next if x < 2 && y < 2

                weights[(2 * y * 8) + (2 * x)] = interpolate(frequencies[(y * 4) + x] - low, high, controls)
              end
            end
            4.times do |y|
              8.times do |x|
                next if x.zero? && y.zero?

                weights[(((2 * y) + 1) * 8) + x] = base4x8[(channel * 32) + (y * 8) + x]
              end
            end
            4.times do |y|
              4.times do |x|
                next if x.zero? && y.zero?

                weights[(2 * y * 8) + (2 * x) + 1] = base4x4[(channel * 16) + (y * 4) + x]
              end
            end
          end
        end
      end
      private_class_method :afv_weights

      def self.dct_weights(rows, columns, params)
        count, channels = params
        channels.flat_map do |encoded|
          bands = [encoded.first]
          encoded.drop(1).each { bands << (bands.last * multiplier(_1)) }
          scale = (count - 1) / (Math.sqrt(2.0) + 1e-6)
          Array.new(rows * columns) do |index|
            x = index % columns
            y = index / columns
            distance = Math.hypot(x * scale / (columns - 1), y * scale / (rows - 1))
            count == 1 ? bands.first : interpolate(distance, Math.sqrt(2.0) + 1e-6, bands)
          end
        end
      end
      private_class_method :dct_weights

      def self.interpolate(position, maximum, values)
        scaled = position * (values.length - 1) / maximum
        index = [scaled.to_i, values.length - 2].min
        a = values[index]
        a * ((values[index + 1] / a)**(scaled - index))
      end
      private_class_method :interpolate

      def self.multiplier(value) = value.positive? ? 1.0 + value : 1.0 / (1.0 - value)
      private_class_method :multiplier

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
