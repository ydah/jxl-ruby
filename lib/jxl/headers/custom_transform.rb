# frozen_string_literal: true

module JXL
  module Headers
    module CustomTransform
      WEIGHT_COUNTS = [15, 55, 210].freeze
      DEFAULT_MATRIX = [11.031566901960783, -9.866943921568629, -0.16462299647058826,
                        -3.254147380392157, 4.418770392156863, -0.16462299647058826,
                        -3.6588512862745097, 2.7129230470588235, 1.9459282392156863].freeze
      DEFAULT_BIASES = Array.new(3, -0.0037930732552754493).freeze
      DEFAULT_QUANT_BIASES = [0.945349926692846, 0.9299455010825141, 0.9500648966626564, 0.145].freeze
      Opsin = Data.define(:inverse_matrix, :biases, :quant_biases)
      TransformData = Data.define(:opsin, :weights)

      module_function

      def read(reader, xyb_encoded:)
        return defaults if Bit::Field.read_bool(reader)

        opsin = xyb_encoded ? read_opsin(reader) : nil
        mask = reader.read(3)
        weights = WEIGHT_COUNTS.each_with_index.map do |count, index|
          mask[index].zero? ? nil : Array.new(count) { Bit::Field.f16(reader) }
        end
        TransformData.new(opsin:, weights:)
      end

      def read_opsin(reader)
        return default_opsin if Bit::Field.read_bool(reader)

        Opsin.new(inverse_matrix: Array.new(9) { Bit::Field.f16(reader) },
                  biases: Array.new(3) { Bit::Field.f16(reader) },
                  quant_biases: Array.new(4) { Bit::Field.f16(reader) })
      end
      private_class_method :read_opsin

      def defaults = TransformData.new(opsin: default_opsin, weights: Array.new(3))
      private_class_method :defaults

      def default_opsin
        Opsin.new(inverse_matrix: DEFAULT_MATRIX, biases: DEFAULT_BIASES, quant_biases: DEFAULT_QUANT_BIASES)
      end
      private_class_method :default_opsin
    end
  end
end
