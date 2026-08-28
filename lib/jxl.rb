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
require_relative "jxl/io/pgx"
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
require_relative "jxl/color/gamut"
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
require_relative "jxl/decoder"

module JXL
  module_function

  # Encodes an image as a lossless Modular JPEG XL codestream.
  def encode(image, **) = Encoder.new(image, **).encode

  # Reads basic image metadata without decoding pixels.
  def info(data, **) = BasicInfo.read(data, **)

  # Decodes a JPEG XL codestream or container into an Image.
  def decode(data, pixel_format: :native, color_space: :original, desired_scale: 1,
             max_pixels: 100_000_000, max_memory: 2 << 30, strict: true,
             apply_orientation: true, render_spot_colors: true) # rubocop:disable Metrics/AbcSize,Metrics/CyclomaticComplexity,Metrics/ParameterLists
    validate_options!(pixel_format, color_space, desired_scale)
    frames = Codestream::Reader.new(data, max_pixels:).read_all_headers
    enforce_memory_limit!(frames.first.basic_info, max_memory)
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
        if !frame.duration.zero? || frame.last
          displayed << Frame.new(planes: output.channels, duration: frame.duration, timecode: frame.timecode,
                                 name: frame.name, blend_info: frame.blend)
        end
      end
    end
    output ||= raise(CorruptError, "codestream has no display frame")
    encoding = frames.first.basic_info.metadata.colour_encoding
    profile = if encoding.want_icc && frames.first.frame_header.colour_transform == :xyb
                Color::ICCProfile.create(encoding.with(want_icc: false, transfer_function: 8))
              else
                frames.first.icc_profile || Color::ICCProfile.create(encoding)
              end
    output = output.with(frames: displayed.freeze, icc_profile: profile)
    output = convert_output_colour(output, color_space)
    output = downsample(output, desired_scale) unless desired_scale == 1
    validate_samples!(output, strict)
  end

  def validate_options!(pixel_format, color_space, desired_scale)
    raise ArgumentError, "invalid pixel format" unless %i[native rgba8 rgba16 float32].include?(pixel_format)
    raise ArgumentError, "invalid color space" unless %i[original srgb linear_srgb].include?(color_space)
    raise ArgumentError, "invalid desired scale" unless [1, 2, 4, 8].include?(desired_scale)
  end
  private_class_method :validate_options!

  def enforce_memory_limit!(basic, limit)
    return unless limit

    channels = 3 + basic.metadata.extra_channels.length
    estimate = basic.width * basic.height * channels * 64
    raise ResourceLimitError, "decoded image exceeds memory limit" if estimate > limit
  end
  private_class_method :enforce_memory_limit!

  def convert_output_colour(image, target)
    return image if target == :original

    encoding = image.metadata.colour_encoding
    channels = image.channels.map do |source|
      Plane.new(source.width, source.height).tap { |plane| plane.data.replace(source.data) }
    end
    if encoding.want_icc
      Color::Transfer.from_linear!(channels, 13) if target == :srgb
      return image.with(channels:)
    end

    intensity = image.metadata.tone_mapping.intensity_target
    Color::Transfer.to_linear!(channels, encoding.transfer_function, gamma: encoding.gamma,
                                                                     intensity_target: intensity)
    Color::Gamut.to_srgb!(channels, encoding)
    Color::Transfer.from_linear!(channels, 13) if target == :srgb
    image.with(channels:)
  end
  private_class_method :convert_output_colour

  def downsample(image, scale)
    width = Num.ceil_div(image.width, scale)
    height = Num.ceil_div(image.height, scale)
    channels = image.channels.map do |source|
      Plane.new(width, height).tap do |target|
        height.times do |y|
          width.times do |x|
            target[x, y] = source[[x * scale, source.width - 1].min, [y * scale, source.height - 1].min]
          end
        end
      end
    end
    image.with(width:, height:, channels:)
  end
  private_class_method :downsample

  def validate_samples!(image, strict)
    image.channels.each do |plane|
      plane.data.map! do |value|
        next value if value.finite?
        raise CorruptError, "non-finite decoded sample" if strict

        0.0
      end
    end
    image
  end
  private_class_method :validate_samples!

  def convert_modular_colour(image, parsed)
    return image unless parsed.frame_header.colour_transform == :xyb

    opsin = parsed.transform_data.opsin
    channels = Color::Opsin.to_linear(image.channels, opsin,
                                      intensity_target: image.metadata.tone_mapping.intensity_target)
    encoding = image.metadata.colour_encoding
    return image.with(channels:) if encoding.want_icc

    Color::Transfer.from_linear!(
      channels, encoding.transfer_function, gamma: encoding.gamma,
                                            intensity_target: image.metadata.tone_mapping.intensity_target
    )
    image.with(channels:)
  end
  private_class_method :convert_modular_colour
end
