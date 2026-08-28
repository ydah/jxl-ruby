# frozen_string_literal: true

module JXL
  module Headers
    ColourEncoding = Data.define(:want_icc, :colour_space, :white_point, :primaries,
                                 :transfer_function, :gamma, :rendering_intent,
                                 :white_point_xy, :primaries_xy)

    class ColourEncoding
      DEFAULT = { want_icc: false, colour_space: 0, white_point: 1, primaries: 1,
                  transfer_function: 13, gamma: nil, rendering_intent: 1,
                  white_point_xy: nil, primaries_xy: nil }.freeze
      CUSTOM_XY = [Bit::Field.bits(19), Bit::Field.bits_offset(19, 524_288),
                   Bit::Field.bits_offset(20, 1_048_576), Bit::Field.bits_offset(21, 2_097_152)].freeze

      def self.read(reader)
        return new(**DEFAULT) if Bit::Field.read_bool(reader)

        want_icc = Bit::Field.read_bool(reader)
        colour_space = Bit::Field.enum(reader)
        values = DEFAULT.merge(want_icc:, colour_space:)
        unless want_icc
          values[:white_point], values[:white_point_xy] = read_white_point(reader, colour_space)
          values[:primaries], values[:primaries_xy] = read_primaries(reader, colour_space)
          values[:transfer_function], values[:gamma] = read_transfer_function(reader, colour_space)
          values[:rendering_intent] = Bit::Field.enum(reader)
        end
        new(**values)
      end

      def self.read_white_point(reader, colour_space)
        return [1, nil] if colour_space == 2

        value = Bit::Field.enum(reader)
        [value, value == 2 ? read_xy(reader) : nil]
      end
      private_class_method :read_white_point

      def self.read_primaries(reader, colour_space)
        return [1, nil] if [1, 2].include?(colour_space)

        value = Bit::Field.enum(reader)
        [value, value == 2 ? Array.new(3) { read_xy(reader) } : nil]
      end
      private_class_method :read_primaries

      def self.read_xy(reader) = Array.new(2) { Num.unpack_signed(Bit::Field.u32(reader, *CUSTOM_XY)) / 1_000_000.0 }
      private_class_method :read_xy

      def self.read_transfer_function(reader, colour_space)
        return [nil, 3_333_333] if colour_space == 2

        have_gamma = Bit::Field.read_bool(reader)
        if have_gamma
          gamma = reader.read(24)
          raise CorruptError, "invalid gamma" unless gamma.between?(1, 10_000_000)

          [nil, gamma]
        else
          [Bit::Field.enum(reader), nil]
        end
      end
      private_class_method :read_transfer_function
    end
  end
end
