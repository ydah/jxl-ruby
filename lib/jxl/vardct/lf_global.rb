# frozen_string_literal: true

module JXL
  module VarDCT
    LFGlobal = Data.define(:dequant, :quantizer, :block_context_map, :chroma_from_luma, :modular_state) do
      def self.read(reader, frame)
        raise UnsupportedFeatureError, "VarDCT image features" unless frame.flags.nobits?(1 | 2 | 16)

        dequant = Dequant.read_dc(reader)
        quantizer = Quantizer.read(reader)
        block_context_map = BlockContextMap.read(reader)
        chroma_from_luma = ChromaFromLuma.read_dc(reader)
        modular_state = Modular::Stream.read_global_state(reader)
        new(dequant:, quantizer:, block_context_map:, chroma_from_luma:, modular_state:)
      end
    end
  end
end
