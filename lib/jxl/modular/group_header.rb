# frozen_string_literal: true

module JXL
  module Modular
    WeightedHeader = Data.define(:p, :weights)
    Squeeze = Data.define(:horizontal, :in_place, :begin_channel, :num_channels)
    Transform = Data.define(:id, :begin_channel, :rct_type, :num_channels, :num_colors, :num_deltas,
                            :predictor, :squeezes)
    GroupHeader = Data.define(:use_global_tree, :weighted, :transforms) do
      def self.read(reader)
        use_global_tree = Bit::Field.read_bool(reader)
        weighted = read_weighted(reader)
        count = Bit::Field.u32(reader, Bit::Field.val(0), Bit::Field.val(1),
                               Bit::Field.bits_offset(4, 2), Bit::Field.bits_offset(8, 18))
        raise ResourceLimitError, "too many modular transforms" if count > 256

        transforms = Array.new(count) { read_transform(reader) }
        new(use_global_tree:, weighted:, transforms:)
      end

      def self.read_weighted(reader)
        return WeightedHeader.new(p: [16, 10, 7, 7, 7, 0, 0], weights: [13, 12, 12, 12]) if Bit::Field.read_bool(reader)

        WeightedHeader.new(p: Array.new(7) { reader.read(5) }, weights: Array.new(4) { reader.read(4) })
      end
      private_class_method :read_weighted

      def self.read_transform(reader)
        id = Bit::Field.u32(reader, Bit::Field.val(0), Bit::Field.val(1), Bit::Field.val(2), Bit::Field.val(3))
        raise CorruptError, "invalid modular transform" if id == 3

        return read_squeeze(reader, id) if id == 2

        begin_channel = read_channel(reader)
        return read_palette(reader, id, begin_channel) if id == 1

        rct_type = Bit::Field.u32(reader, Bit::Field.val(6), Bit::Field.bits(2),
                                  Bit::Field.bits_offset(4, 2), Bit::Field.bits_offset(6, 10))
        raise CorruptError, "invalid RCT transform" if rct_type >= 42

        Transform.new(id:, begin_channel:, rct_type:, num_channels: nil, num_colors: nil, num_deltas: nil,
                      predictor: nil, squeezes: [])
      end
      private_class_method :read_transform

      def self.read_palette(reader, id, begin_channel)
        num_channels = Bit::Field.u32(reader, Bit::Field.val(1), Bit::Field.val(3), Bit::Field.val(4),
                                      Bit::Field.bits_offset(13, 1))
        num_colors = Bit::Field.u32(reader, Bit::Field.bits_offset(8, 0), Bit::Field.bits_offset(10, 256),
                                    Bit::Field.bits_offset(12, 1280), Bit::Field.bits_offset(16, 5376))
        num_deltas = Bit::Field.u32(reader, Bit::Field.val(0), Bit::Field.bits_offset(8, 1),
                                    Bit::Field.bits_offset(10, 257), Bit::Field.bits_offset(16, 1281))
        predictor = reader.read(4)
        raise CorruptError, "invalid palette predictor" if predictor >= 14

        Transform.new(id:, begin_channel:, rct_type: nil, num_channels:, num_colors:, num_deltas:,
                      predictor:, squeezes: [])
      end
      private_class_method :read_palette

      def self.read_squeeze(reader, id)
        count = Bit::Field.u32(reader, Bit::Field.val(0), Bit::Field.bits_offset(4, 1),
                               Bit::Field.bits_offset(6, 9), Bit::Field.bits_offset(8, 41))
        squeezes = Array.new(count) do
          Squeeze.new(horizontal: Bit::Field.read_bool(reader), in_place: Bit::Field.read_bool(reader),
                      begin_channel: read_channel(reader),
                      num_channels: Bit::Field.u32(reader, Bit::Field.val(1), Bit::Field.val(2),
                                                   Bit::Field.val(3), Bit::Field.bits_offset(4, 4)))
        end
        Transform.new(id:, begin_channel: nil, rct_type: nil, num_channels: nil, num_colors: nil,
                      num_deltas: nil, predictor: nil, squeezes:)
      end
      private_class_method :read_squeeze

      def self.read_channel(reader)
        Bit::Field.u32(reader, Bit::Field.bits(3), Bit::Field.bits_offset(6, 8),
                       Bit::Field.bits_offset(10, 72), Bit::Field.bits_offset(13, 1096))
      end
      private_class_method :read_channel
    end
  end
end
