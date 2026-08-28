# frozen_string_literal: true

module JXL
  module VarDCT
    LFGlobal = Data.define(:dequant, :quantizer, :block_context_map, :chroma_from_luma,
                           :modular_state, :modular_group, :extra_channels, :noise, :patches, :splines) do
      def self.read(reader, frame, metadata = nil, references: [])
        patches = if frame.flags.anybits?(2)
                    Features::Patches.read(reader, frame.encoded_width, frame.encoded_height,
                                           metadata.extra_channels.length, references)
                  end
        splines = Features::Splines.read(reader, frame.encoded_width, frame.encoded_height) if frame.flags.anybits?(16)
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
        shifts = frame.extra_channel_upsampling.first(shapes.length).map do |upsampling|
          shift = upsampling.bit_length - frame.upsampling.bit_length
          [shift, shift]
        end
        modular_group = unless shapes.empty?
                          Modular::Decoder.read_grouped_stream(
                            reader, shapes, state: modular_state, metadata:,
                                            group_dim: 128 << frame.group_size_shift, shifts:
                          )
                        end
        extra_channels = modular_group&.channels || []
        new(dequant:, quantizer:, block_context_map:, chroma_from_luma:, modular_state:,
            modular_group:, extra_channels:, noise:, patches:, splines:)
      end
    end
  end
end
