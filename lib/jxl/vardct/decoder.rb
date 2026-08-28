# frozen_string_literal: true

module JXL
  module VarDCT
    module Decoder
      module_function

      def decode(parsed)
        unless parsed.frame_header.passes.count.eql?(1)
          raise UnsupportedFeatureError, "multi-pass VarDCT frame decoding"
        end

        global, lf, pass = parsed.sections.one? ? read_single_section(parsed) : read_grouped_sections(parsed)
        channels = Reconstructor.reconstruct(parsed.frame_header, global, lf, pass,
                                             quant_biases: parsed.transform_data.opsin.quant_biases)
        channels = Filter::Gaborish.apply(channels, parsed.frame_header.loop_filter)
        channels = Filter::EPF.apply(channels, parsed.frame_header.loop_filter, global, lf)
        channels = convert_colour(channels, parsed)
        Image.new(width: parsed.frame_header.width, height: parsed.frame_header.height,
                  channels:, metadata: parsed.basic_info.metadata)
      end

      def read_single_section(parsed)
        frame = parsed.frame_header
        reader = Bit::Reader.new(parsed.sections.first)
        global = LFGlobal.read(reader, frame)
        lf = LFGroup.read(reader, frame, parsed.basic_info.metadata, global)
        hf = HFGlobal.read(reader, frame, global, [lf])
        [global, lf, PassGroup.read(reader, frame, global, lf, hf)]
      end
      private_class_method :read_single_section

      def read_grouped_sections(parsed)
        frame = parsed.frame_header
        dc_groups = dc_group_count(frame)
        raise UnsupportedFeatureError, "multiple VarDCT DC groups" unless dc_groups == 1

        global = LFGlobal.read(section_reader(parsed, 0), frame)
        lf = LFGroup.read(section_reader(parsed, 1), frame, parsed.basic_info.metadata, global)
        hf = HFGlobal.read(section_reader(parsed, 2), frame, global, [lf])
        count = Num.ceil_div(frame.width, 256) * Num.ceil_div(frame.height, 256)
        blocks = count.times.flat_map do |group|
          reader = section_reader(parsed, 3 + group)
          PassGroup.read(reader, frame, global, lf, hf, group_index: group).blocks
        end
        [global, lf, PassGroup.new(blocks:)]
      end
      private_class_method :read_grouped_sections

      def dc_group_count(frame)
        Num.ceil_div(Num.ceil_div(frame.width, 8), 256) * Num.ceil_div(Num.ceil_div(frame.height, 8), 256)
      end
      private_class_method :dc_group_count

      def section_reader(parsed, index) = Bit::Reader.new(parsed.sections.fetch(index))
      private_class_method :section_reader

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
