# frozen_string_literal: true

module JXL
  module Headers
    ExtraChannel = Data.define(:type, :bit_depth, :dim_shift, :name, :alpha_associated, :spot_colour, :cfa_channel)
    Animation = Data.define(:ticks_numerator, :ticks_denominator, :loops, :have_timecodes)
    ToneMapping = Data.define(:intensity_target, :min_nits, :relative_to_max_display, :linear_below)
    ImageMetadata = Data.define(:orientation, :intrinsic_size, :preview_size, :animation, :bit_depth,
                                :modular_16_bit_buffer, :extra_channels, :xyb_encoded, :colour_encoding,
                                :tone_mapping, :extensions) do
      def self.read(reader, max_pixels: 100_000_000)
        return defaults if Bit::Field.read_bool(reader)

        extra_fields = Bit::Field.read_bool(reader)
        optional = extra_fields ? read_optional_fields(reader, max_pixels) : {}
        bit_depth = BitDepth.read(reader)
        modular_16_bit_buffer = Bit::Field.read_bool(reader)
        count = Bit::Field.u32(reader, Bit::Field.val(0), Bit::Field.val(1),
                               Bit::Field.bits_offset(4, 2), Bit::Field.bits_offset(12, 1))
        raise ResourceLimitError, "too many extra channels" if count > 256

        extra_channels = Array.new(count) { read_extra_channel(reader) }
        xyb_encoded = Bit::Field.read_bool(reader)
        colour_encoding = ColourEncoding.read(reader)
        tone_mapping = extra_fields ? read_tone_mapping(reader) : default_tone_mapping
        Bit::Field.skip_extensions(reader)
        new(orientation: optional.fetch(:orientation, 1), intrinsic_size: optional[:intrinsic_size],
            preview_size: optional[:preview_size], animation: optional[:animation], bit_depth:,
            modular_16_bit_buffer:, extra_channels:, xyb_encoded:, colour_encoding:, tone_mapping:, extensions: 0)
      end

      def self.defaults
        new(orientation: 1, intrinsic_size: nil, preview_size: nil, animation: nil,
            bit_depth: BitDepth.new(floating_point: false, bits_per_sample: 8, exponent_bits: 0),
            modular_16_bit_buffer: true, extra_channels: [], xyb_encoded: true,
            colour_encoding: ColourEncoding.new(**ColourEncoding::DEFAULT),
            tone_mapping: default_tone_mapping, extensions: 0)
      end

      def self.read_optional_fields(reader, max_pixels)
        values = { orientation: reader.read(3) + 1 }
        values[:intrinsic_size] = SizeHeader.read(reader, max_pixels:) if Bit::Field.read_bool(reader)
        values[:preview_size] = read_preview_size(reader) if Bit::Field.read_bool(reader)
        values[:animation] = read_animation(reader) if Bit::Field.read_bool(reader)
        values
      end
      private_class_method :read_optional_fields

      def self.read_preview_size(reader)
        div8 = Bit::Field.read_bool(reader)
        if div8
          distributions = [Bit::Field.val(16), Bit::Field.val(32), Bit::Field.bits_offset(5, 1),
                           Bit::Field.bits_offset(9, 33)]
          height = Bit::Field.u32(reader, *distributions) * 8
        else
          distributions = [Bit::Field.bits_offset(6, 1), Bit::Field.bits_offset(8, 65),
                           Bit::Field.bits_offset(10, 321), Bit::Field.bits_offset(12, 1345)]
          height = Bit::Field.u32(reader, *distributions)
        end
        ratio = reader.read(3)
        width = if ratio.zero?
                  Bit::Field.u32(reader, *distributions) * (div8 ? 8 : 1)
                else
                  ratio_width(height, ratio)
                end
        SizeHeader.new(width:, height:)
      end
      private_class_method :read_preview_size

      def self.ratio_width(height, ratio)
        numerator, denominator = SizeHeader::RATIOS.fetch(ratio - 1)
        height * numerator / denominator
      end
      private_class_method :ratio_width

      def self.read_animation(reader)
        numerator = Bit::Field.u32(reader, Bit::Field.val(100), Bit::Field.val(1000),
                                   Bit::Field.bits_offset(10, 1), Bit::Field.bits_offset(30, 1))
        denominator = Bit::Field.u32(reader, Bit::Field.val(1), Bit::Field.val(1001),
                                     Bit::Field.bits_offset(8, 1), Bit::Field.bits_offset(10, 1))
        loops = Bit::Field.u32(reader, Bit::Field.val(0), Bit::Field.bits(3),
                               Bit::Field.bits(16), Bit::Field.bits(32))
        Animation.new(ticks_numerator: numerator, ticks_denominator: denominator,
                      loops:, have_timecodes: Bit::Field.read_bool(reader))
      end
      private_class_method :read_animation

      def self.read_extra_channel(reader)
        return default_extra_channel if Bit::Field.read_bool(reader)

        type = Bit::Field.enum(reader)
        bit_depth = BitDepth.read(reader)
        dim_shift = Bit::Field.u32(reader, Bit::Field.val(0), Bit::Field.val(3),
                                   Bit::Field.val(4), Bit::Field.bits_offset(3, 1))
        raise CorruptError, "extra-channel shift too large" if (1 << dim_shift) > 8

        name = Bit::Field.string(reader)
        alpha_associated = type.zero? ? Bit::Field.read_bool(reader) : false
        spot_colour = type == 2 ? Array.new(4) { Bit::Field.f16(reader) } : nil
        cfa_channel = if type == 5
                        Bit::Field.u32(reader, Bit::Field.val(1), Bit::Field.bits(2),
                                       Bit::Field.bits_offset(4, 3), Bit::Field.bits_offset(8, 19))
                      end
        ExtraChannel.new(type:, bit_depth:, dim_shift:, name:, alpha_associated:, spot_colour:, cfa_channel:)
      end
      private_class_method :read_extra_channel

      def self.default_extra_channel
        ExtraChannel.new(type: 0, bit_depth: BitDepth.new(floating_point: false, bits_per_sample: 8, exponent_bits: 0),
                         dim_shift: 0, name: "", alpha_associated: false, spot_colour: nil, cfa_channel: nil)
      end
      private_class_method :default_extra_channel

      def self.read_tone_mapping(reader)
        return default_tone_mapping if Bit::Field.read_bool(reader)

        ToneMapping.new(intensity_target: Bit::Field.f16(reader), min_nits: Bit::Field.f16(reader),
                        relative_to_max_display: Bit::Field.read_bool(reader), linear_below: Bit::Field.f16(reader))
      end
      private_class_method :read_tone_mapping

      def self.default_tone_mapping
        ToneMapping.new(intensity_target: 255.0, min_nits: 0.0, relative_to_max_display: false, linear_below: 0.0)
      end
      private_class_method :default_tone_mapping
    end
  end
end
