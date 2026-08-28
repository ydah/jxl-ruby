# frozen_string_literal: true

module JXL
  module Modular
    WeightedHeader = Data.define(:p, :weights)
    Transform = Data.define(:id, :begin_channel, :rct_type)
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

        unless id.zero?
          raise UnsupportedFeatureError, id == 1 ? "palette transform" : "squeeze transform"
        end

        begin_channel = Bit::Field.u32(reader, Bit::Field.bits(3), Bit::Field.bits_offset(6, 8),
                                       Bit::Field.bits_offset(10, 72), Bit::Field.bits_offset(13, 1096))
        rct_type = Bit::Field.u32(reader, Bit::Field.val(6), Bit::Field.bits(2),
                                  Bit::Field.bits_offset(4, 2), Bit::Field.bits_offset(6, 10))
        raise CorruptError, "invalid RCT transform" if rct_type >= 42

        Transform.new(id:, begin_channel:, rct_type:)
      end
      private_class_method :read_transform
    end
  end
end
