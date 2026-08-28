# frozen_string_literal: true

module JXL
  module Headers
    module CustomTransform
      WEIGHT_COUNTS = [15, 55, 210].freeze

      module_function

      def read(reader, xyb_encoded:)
        return if Bit::Field.read_bool(reader)

        read_opsin(reader) if xyb_encoded
        mask = reader.read(3)
        WEIGHT_COUNTS.each_with_index do |count, index|
          count.times { Bit::Field.f16(reader) } unless mask[index].zero?
        end
      end

      def read_opsin(reader)
        return if Bit::Field.read_bool(reader)

        16.times { Bit::Field.f16(reader) }
      end
      private_class_method :read_opsin
    end
  end
end
