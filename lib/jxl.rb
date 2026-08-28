# frozen_string_literal: true

require_relative "jxl/version"
require_relative "jxl/errors"
require_relative "jxl/num"
require_relative "jxl/plane"
require_relative "jxl/image"
require_relative "jxl/trace"
require_relative "jxl/io/npy"
require_relative "jxl/io/ppm"
require_relative "jxl/io/pam"
require_relative "jxl/io/pfm"
require_relative "jxl/io/png"
require_relative "jxl/dct"
require_relative "jxl/container/signature"
require_relative "jxl/container/box"
require_relative "jxl/container/parser"
require_relative "jxl/bit/reader"
require_relative "jxl/bit/writer"
require_relative "jxl/bit/field"
require_relative "jxl/entropy/hybrid_uint"
require_relative "jxl/entropy/prefix_code"
require_relative "jxl/entropy/encoder"
require_relative "jxl/entropy/ans_distribution"
require_relative "jxl/entropy/decoder"
require_relative "jxl/entropy/icc_stream"
require_relative "jxl/entropy/permutation"
require_relative "jxl/vardct/ac_strategy"
require_relative "jxl/vardct/dequant"
require_relative "jxl/vardct/quantizer"
require_relative "jxl/vardct/block_context_map"
require_relative "jxl/vardct/chroma_from_luma"
require_relative "jxl/modular/ma_tree"
require_relative "jxl/modular/predictor"
require_relative "jxl/modular/weighted"
require_relative "jxl/modular/group_header"
require_relative "jxl/modular/transform"
require_relative "jxl/modular/decoder"
require_relative "jxl/modular/stream"
require_relative "jxl/vardct/lf_global"
require_relative "jxl/vardct/lf_group"
require_relative "jxl/vardct/coeff_order"
require_relative "jxl/vardct/hf_global"
require_relative "jxl/vardct/pass_group"
require_relative "jxl/vardct/reconstructor"
require_relative "jxl/color/opsin"
require_relative "jxl/color/transfer"
require_relative "jxl/color/ycbcr"
require_relative "jxl/color/icc_profile"
require_relative "jxl/filter/gaborish"
require_relative "jxl/filter/epf"
require_relative "jxl/features/upsampling"
require_relative "jxl/features/noise"
require_relative "jxl/features/patches"
require_relative "jxl/features/splines"
require_relative "jxl/features/spot_colour"
require_relative "jxl/render/blender"
require_relative "jxl/render/orientation"
require_relative "jxl/vardct/decoder"
require_relative "jxl/headers/size_header"
require_relative "jxl/headers/bit_depth"
require_relative "jxl/headers/colour_encoding"
require_relative "jxl/headers/image_metadata"
require_relative "jxl/headers/custom_transform"
require_relative "jxl/headers/frame_header"
require_relative "jxl/frame/toc"
require_relative "jxl/basic_info"
require_relative "jxl/codestream/reader"
require_relative "jxl/encoder"

module JXL
  module_function

  def encode(image, **) = Encoder.new(image, **).encode

  def info(data, **) = BasicInfo.read(data, **)

  def decode(data, apply_orientation: true, render_spot_colors: true, **) # rubocop:disable Metrics/AbcSize,Metrics/CyclomaticComplexity
    frames = Codestream::Reader.new(data, **).read_all_headers
    references = Array.new(4)
    dc_frames = Array.new(4)
    output = nil
    displayed = []
    frames.each do |parsed|
      frame = parsed.frame_header
      raw = if frame.encoding == :vardct
              VarDCT::Decoder.decode(parsed, references:, dc_frames:)
            else
              Modular::Decoder.decode_parsed(parsed, render: true, references:)
            end
      if frame.type == 1
        dc_frames[frame.dc_level - 1] = raw
        next
      end
      image = frame.encoding == :modular ? convert_modular_colour(raw, parsed) : raw
      if frame.type == 2
        references[frame.save_as_reference] = frame.save_before_colour_transform ? raw : image
      else
        composed = Render::Blender.compose(image, frame, references, parsed.basic_info.width, parsed.basic_info.height)
        if !frame.last && (frame.duration.zero? || !frame.save_as_reference.zero?)
          references[frame.save_as_reference] = frame.save_before_colour_transform ? raw : composed
        end
        rendered = render_spot_colors ? Features::SpotColour.apply(composed) : composed
        output = apply_orientation ? Render::Orientation.apply(rendered) : rendered
        displayed << Frame.new(planes: output.channels, duration: frame.duration, timecode: frame.timecode,
                               name: frame.name, blend_info: frame.blend)
      end
    end
    output ||= raise(CorruptError, "codestream has no display frame")
    profile = frames.first.icc_profile || Color::ICCProfile.create(frames.first.basic_info.metadata.colour_encoding)
    output.with(frames: displayed.freeze, icc_profile: profile)
  end

  def convert_modular_colour(image, parsed)
    return image unless parsed.frame_header.colour_transform == :xyb

    opsin = parsed.transform_data.opsin
    channels = Color::Opsin.to_linear(image.channels, opsin,
                                      intensity_target: image.metadata.tone_mapping.intensity_target)
    encoding = image.metadata.colour_encoding
    Color::Transfer.from_linear!(
      channels, encoding.transfer_function, gamma: encoding.gamma,
                                            intensity_target: image.metadata.tone_mapping.intensity_target
    )
    image.with(channels:)
  end
  private_class_method :convert_modular_colour
end
