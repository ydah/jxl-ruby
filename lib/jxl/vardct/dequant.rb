# frozen_string_literal: true

module JXL
  module VarDCT
    class Dequant
      DEFAULT_DC = [1.0 / 4096, 1.0 / 512, 1.0 / 256].freeze

      attr_reader :dc

      def initialize(dc = DEFAULT_DC)
        @dc = dc
      end

      def self.read_dc(reader)
        return new if Bit::Field.read_bool(reader)

        dc = Array.new(3) { Bit::Field.f16(reader) / 128.0 }
        raise CorruptError, "invalid DC quantization" unless dc.all?(&:positive?)

        new(dc.freeze)
      end
    end
  end
end
