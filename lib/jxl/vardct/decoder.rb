# frozen_string_literal: true

module JXL
  module VarDCT
    module Decoder
      module_function

      def decode(parsed)
        raise UnsupportedFeatureError, "multi-section VarDCT frame decoding" unless parsed.sections.one?
        unless parsed.frame_header.passes.count.eql?(1)
          raise UnsupportedFeatureError, "multi-pass VarDCT frame decoding"
        end

        reader = Bit::Reader.new(parsed.sections.first)
        global = LFGlobal.read(reader, parsed.frame_header)
        lf = LFGroup.read(reader, parsed.frame_header, parsed.basic_info.metadata, global)
        hf = HFGlobal.read(reader, parsed.frame_header, global, [lf])
        pass = PassGroup.read(reader, parsed.frame_header, global, lf, hf)
        channels = Reconstructor.reconstruct(parsed.frame_header, global, lf, pass)
        channels = convert_colour(channels, parsed)
        reader.close!
        Image.new(width: parsed.frame_header.width, height: parsed.frame_header.height,
                  channels:, metadata: parsed.basic_info.metadata)
      end

      def convert_colour(channels, parsed)
        frame = parsed.frame_header
        return channels unless frame.colour_transform == :xyb

        opsin = parsed.transform_data.opsin
        linear = Color::Opsin.to_linear(channels, opsin,
                                        intensity_target: parsed.basic_info.metadata.tone_mapping.intensity_target)
        encoding = parsed.basic_info.metadata.colour_encoding
        Color::Transfer.from_linear!(linear, encoding.transfer_function, gamma: encoding.gamma)
      end
      private_class_method :convert_colour
    end
  end
end
