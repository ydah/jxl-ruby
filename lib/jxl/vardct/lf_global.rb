# frozen_string_literal: true

module JXL
  module VarDCT
    LFGlobal = Data.define(:dequant, :quantizer, :block_context_map, :chroma_from_luma,
                           :modular_state, :extra_channels, :noise) do
      def self.read(reader, frame, metadata = nil)
        raise UnsupportedFeatureError, "VarDCT image features" unless frame.flags.nobits?(2 | 16)

        noise = frame.flags.anybits?(1) ? Array.new(8) { reader.read(10) / 1024.0 } : nil
        dequant = Dequant.read_dc(reader)
        quantizer = Quantizer.read(reader)
        block_context_map = BlockContextMap.read(reader)
        chroma_from_luma = ChromaFromLuma.read_dc(reader)
        modular_state = Modular::Stream.read_global_state(reader)
        shapes = if metadata
                   metadata.extra_channels.each_index.map do |index|
                     upsampling = frame.extra_channel_upsampling[index]
                     [Num.ceil_div(frame.width, upsampling), Num.ceil_div(frame.height, upsampling)]
                   end
                 else
                   []
                 end
        extra_channels = Modular::Stream.decode(
          reader, shapes, state: modular_state, stream_id: 0, metadata:
        ).channels
        new(dequant:, quantizer:, block_context_map:, chroma_from_luma:, modular_state:, extra_channels:, noise:)
      end
    end
  end
end
