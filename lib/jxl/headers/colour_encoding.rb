# frozen_string_literal: true

module JXL
  module Headers
    ColourEncoding = Data.define(:want_icc, :colour_space, :white_point, :primaries,
                                 :transfer_function, :gamma, :rendering_intent)

    class ColourEncoding
      DEFAULT = { want_icc: false, colour_space: 0, white_point: 1, primaries: 1,
                  transfer_function: 13, gamma: nil, rendering_intent: 1 }.freeze
      CUSTOM_XY = [Bit::Field.bits(19), Bit::Field.bits_offset(19, 524_288),
                   Bit::Field.bits_offset(20, 1_048_576), Bit::Field.bits_offset(21, 2_097_152)].freeze

      def self.read(reader)
        return new(**DEFAULT) if Bit::Field.read_bool(reader)

        want_icc = Bit::Field.read_bool(reader)
        colour_space = Bit::Field.enum(reader)
        values = DEFAULT.merge(want_icc:, colour_space:)
        unless want_icc
          values[:white_point] = read_white_point(reader, colour_space)
          values[:primaries] = read_primaries(reader, colour_space)
          values[:transfer_function], values[:gamma] = read_transfer_function(reader, colour_space)
          values[:rendering_intent] = Bit::Field.enum(reader)
        end
        new(**values)
      end

      def self.read_white_point(reader, colour_space)
        return 1 if colour_space == 2

        value = Bit::Field.enum(reader)
        2.times { read_custom_xy(reader) } if value == 2
        value
      end
      private_class_method :read_white_point

      def self.read_primaries(reader, colour_space)
        return 1 if [1, 2].include?(colour_space)

        value = Bit::Field.enum(reader)
        6.times { read_custom_xy(reader) } if value == 2
        value
      end
      private_class_method :read_primaries

      def self.read_custom_xy(reader) = Num.unpack_signed(Bit::Field.u32(reader, *CUSTOM_XY))
      private_class_method :read_custom_xy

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
