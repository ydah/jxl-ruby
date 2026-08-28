# frozen_string_literal: true

module JXL
  module VarDCT
    module Decoder
      module_function

      def decode(parsed, references: [], dc_frames: [])
        global, lf, pass = if parsed.sections.one?
                             read_single_section(parsed, references, dc_frames)
                           else
                             read_grouped_sections(parsed, references, dc_frames)
                           end
        frame = parsed.frame_header
        if frame.flags.nobits?(128 | 32) && frame.max_hshift.zero? && frame.max_vshift.zero?
          LFGroup.smooth!(lf, global.quantizer.dc_steps(global.dequant))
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

      def read_single_section(parsed, references, dc_frames)
        frame = parsed.frame_header
        reader = Bit::Reader.new(parsed.sections.first)
        global = LFGlobal.read(reader, frame, parsed.basic_info.metadata, references:)
        lf = LFGroup.read(reader, frame, parsed.basic_info.metadata, global, dc_frame: dc_frames[frame.dc_level])
        hf = HFGlobal.read(reader, frame, global, [lf], metadata: parsed.basic_info.metadata)
        passes = frame.passes.count.times.map { |pass| PassGroup.read(reader, frame, global, lf, hf, pass_index: pass) }
        global = finish_extra_channels(global)
        [global, lf, PassGroup.merge(passes)]
      end
      private_class_method :read_single_section

      def read_grouped_sections(parsed, references, dc_frames)
        frame = parsed.frame_header
        dc_groups = dc_group_count(frame)
        global = LFGlobal.read(section_reader(parsed, 0), frame, parsed.basic_info.metadata, references:)
        lf_groups = Array.new(dc_groups) do |group|
          LFGroup.read(section_reader(parsed, 1 + group), frame, parsed.basic_info.metadata, global,
                       group_index: group, group_count: dc_groups, dc_frame: dc_frames[frame.dc_level])
        end
        lf = LFGroup.merge(lf_groups, frame)
        hf = HFGlobal.read(section_reader(parsed, 1 + dc_groups), frame, global, lf_groups,
                           metadata: parsed.basic_info.metadata)
        group_dim = 128 << frame.group_size_shift
        count = Num.ceil_div(frame.encoded_width, group_dim) * Num.ceil_div(frame.encoded_height, group_dim)
        blocks = count.times.flat_map do |group|
          passes = frame.passes.count.times.map do |pass|
            reader = section_reader(parsed, 2 + dc_groups + (pass * count) + group)
            PassGroup.read(reader, frame, global, lf, hf, pass_index: pass, group_index: group)
          end
          PassGroup.merge(passes).blocks
        end
        global = finish_extra_channels(global)
        [global, lf, PassGroup.new(blocks:)]
      end
      private_class_method :read_grouped_sections

      def finish_extra_channels(global)
        return global unless global.modular_group

        global.with(extra_channels: Modular::Decoder.finish_grouped_stream(global.modular_group))
      end
      private_class_method :finish_extra_channels

      def dc_group_count(frame)
        group_dim = 128 << frame.group_size_shift
        Num.ceil_div(frame.blocks_width, group_dim) * Num.ceil_div(frame.blocks_height, group_dim)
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
        return linear if encoding.want_icc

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
