# frozen_string_literal: true

module JXL
  module VarDCT
    module Decoder
      module_function

      def decode(parsed, references: [])
        unless parsed.frame_header.passes.count.eql?(1)
          raise UnsupportedFeatureError, "multi-pass VarDCT frame decoding"
        end

        global, lf, pass = if parsed.sections.one?
                             read_single_section(parsed, references)
                           else
                             read_grouped_sections(parsed, references)
                           end
        channels = Reconstructor.reconstruct(parsed.frame_header, global, lf, pass,
                                             quant_biases: parsed.transform_data.opsin.quant_biases)
        channels.concat(normalize_extra_channels(global.extra_channels, parsed.basic_info.metadata))
        channels = Filter::Gaborish.apply(channels, parsed.frame_header.loop_filter)
        channels = Filter::EPF.apply(channels, parsed.frame_header.loop_filter, global, lf)
        channels = Features::Patches.apply(channels, global.patches, references, parsed.basic_info.metadata)
        channels = Features::Splines.apply(channels, global.splines, global.chroma_from_luma)
        channels = Features::Upsampling.apply(channels, parsed.frame_header, parsed.transform_data)
        channels = Features::Noise.apply(channels, global.noise, global.chroma_from_luma)
        channels = convert_colour(channels, parsed)
        if parsed.basic_info.metadata.colour_encoding.colour_space == 1
          channels = [channels.first] + channels.last(parsed.basic_info.metadata.extra_channels.length)
        end
        channels.map! { crop(_1, parsed.frame_header.width, parsed.frame_header.height) }
        Image.new(width: parsed.frame_header.width, height: parsed.frame_header.height,
                  channels:, metadata: parsed.basic_info.metadata)
      end

      def read_single_section(parsed, references)
        frame = parsed.frame_header
        reader = Bit::Reader.new(parsed.sections.first)
        global = LFGlobal.read(reader, frame, parsed.basic_info.metadata, references:)
        lf = LFGroup.read(reader, frame, parsed.basic_info.metadata, global)
        hf = HFGlobal.read(reader, frame, global, [lf], metadata: parsed.basic_info.metadata)
        [global, lf, PassGroup.read(reader, frame, global, lf, hf)]
      end
      private_class_method :read_single_section

      def read_grouped_sections(parsed, references)
        frame = parsed.frame_header
        dc_groups = dc_group_count(frame)
        global = LFGlobal.read(section_reader(parsed, 0), frame, parsed.basic_info.metadata, references:)
        lf_groups = Array.new(dc_groups) do |group|
          LFGroup.read(section_reader(parsed, 1 + group), frame, parsed.basic_info.metadata, global,
                       group_index: group, group_count: dc_groups)
        end
        lf = LFGroup.merge(lf_groups, frame)
        hf = HFGlobal.read(section_reader(parsed, 1 + dc_groups), frame, global, lf_groups,
                           metadata: parsed.basic_info.metadata)
        count = Num.ceil_div(frame.encoded_width, 256) * Num.ceil_div(frame.encoded_height, 256)
        blocks = count.times.flat_map do |group|
          reader = section_reader(parsed, 2 + dc_groups + group)
          PassGroup.read(reader, frame, global, lf, hf, group_index: group).blocks
        end
        [global, lf, PassGroup.new(blocks:)]
      end
      private_class_method :read_grouped_sections

      def dc_group_count(frame)
        Num.ceil_div(frame.blocks_width, 256) * Num.ceil_div(frame.blocks_height, 256)
      end
      private_class_method :dc_group_count

      def section_reader(parsed, index) = Bit::Reader.new(parsed.sections.fetch(index))
      private_class_method :section_reader

      def convert_colour(channels, parsed)
        frame = parsed.frame_header
        return Color::YCbCr.to_rgb(channels, frame) if frame.colour_transform == :ycbcr
        return channels unless frame.colour_transform == :xyb

        opsin = parsed.transform_data.opsin
        linear = Color::Opsin.to_linear(channels, opsin,
                                        intensity_target: parsed.basic_info.metadata.tone_mapping.intensity_target)
        encoding = parsed.basic_info.metadata.colour_encoding
        Color::Transfer.from_linear!(
          linear, encoding.transfer_function, gamma: encoding.gamma,
                                              intensity_target: parsed.basic_info.metadata.tone_mapping.intensity_target
        )
      end
      private_class_method :convert_colour

      def normalize_extra_channels(channels, metadata)
        channels.each_with_index.map do |plane, index|
          depth = metadata.extra_channels[index].bit_depth
          unless depth.floating_point
            scale = 1.0 / ((1 << depth.bits_per_sample) - 1)
            next Plane.new(plane.width, plane.height).tap { _1.data.replace(plane.data.map { |value| value * scale }) }
          end

          unless depth.bits_per_sample == 32 && depth.exponent_bits == 8
            raise UnsupportedFeatureError, "non-binary32 extra channel"
          end

          Plane.new(plane.width, plane.height).tap do |output|
            output.data.replace(plane.data.map { [Num.u32(_1)].pack("L<").unpack1("e") })
          end
        end
      end
      private_class_method :normalize_extra_channels

      def crop(source, width, height)
        return source if source.width == width && source.height == height

        Plane.new(width, height).tap do |output|
          height.times { |y| output.data[y * width, width] = source.data[y * source.width, width] }
        end
      end
      private_class_method :crop
    end
  end
end
