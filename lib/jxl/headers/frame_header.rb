# frozen_string_literal: true

module JXL
  module Headers
    FRAME_CROP_DISTRIBUTION = [Bit::Field.bits(8), Bit::Field.bits_offset(11, 256),
                               Bit::Field.bits_offset(14, 2304),
                               Bit::Field.bits_offset(30, 18_688)].freeze
    FRAME_UPSAMPLING_DISTRIBUTION = [1, 2, 4, 8].map { |value| Bit::Field.val(value) }.freeze

    Passes = Data.define(:count, :shifts, :downsamples, :last_passes)
    BlendInfo = Data.define(:mode, :alpha_channel, :clamp, :source)
    LoopFilter = Data.define(:gaborish, :gaborish_weights, :epf_iterations, :epf_sharpness,
                             :epf_channel_scale, :epf_zero_flush, :epf_quant_mul,
                             :epf_sigma_scale, :epf_border_sad_mul, :epf_sigma_for_modular)
    FrameHeader = Data.define(:type, :encoding, :flags, :colour_transform, :chroma_subsampling, :upsampling,
                              :extra_channel_upsampling, :group_size_shift, :x_qm_scale, :b_qm_scale,
                              :passes, :dc_level, :origin_x, :origin_y, :width, :height, :blend,
                              :extra_channel_blends, :duration, :timecode, :last, :save_as_reference,
                              :save_before_colour_transform, :name, :loop_filter) do
      def encoded_width = Num.ceil_div(width, upsampling << (3 * dc_level))
      def encoded_height = Num.ceil_div(height, upsampling << (3 * dc_level))
      def blocks_width = Num.ceil_div(encoded_width, 8 << max_hshift) << max_hshift
      def blocks_height = Num.ceil_div(encoded_height, 8 << max_vshift) << max_vshift
      def max_hshift = chroma_subsampling.map(&:first).max
      def max_vshift = chroma_subsampling.map(&:last).max

      def self.read(reader, metadata:, image_width:, image_height:)
        return defaults(metadata, image_width, image_height) if Bit::Field.read_bool(reader)

        values = read_core(reader, metadata)
        read_geometry(reader, values, image_width, image_height)
        read_compositing(reader, values, metadata, image_width, image_height)
        values[:name] = Bit::Field.string(reader)
        values[:loop_filter] = read_loop_filter(reader, values[:encoding])
        Bit::Field.skip_extensions(reader)
        new(**values)
      end

      def self.read_core(reader, metadata)
        type = reader.read(2)
        encoding = Bit::Field.read_bool(reader) ? :modular : :vardct
        flags = Bit::Field.u64(reader)
        colour_transform = if metadata.xyb_encoded
                             :xyb
                           else
                             (Bit::Field.read_bool(reader) ? :ycbcr : :none)
                           end
        chroma_subsampling = if colour_transform == :ycbcr && flags.nobits?(32)
                               read_chroma_subsampling(reader)
                             else
                               Array.new(3) { [0, 0] }
                             end
        upsampling = flags.nobits?(32) ? Bit::Field.u32(reader, *FRAME_UPSAMPLING_DISTRIBUTION) : 1
        extra_upsampling = flags.nobits?(32) ? read_extra_upsampling(reader, metadata, upsampling) : []
        group_shift = encoding == :modular ? reader.read(2) : 1
        x_qm = encoding == :vardct && colour_transform == :xyb ? reader.read(3) : 2
        b_qm = encoding == :vardct && colour_transform == :xyb ? reader.read(3) : 2
        passes = type == 2 ? default_passes : read_passes(reader)
        dc_level = type == 1 ? Bit::Field.u32(reader, *[1, 2, 3, 4].map { |value| Bit::Field.val(value) }) : 0
        { type:, encoding:, flags:, colour_transform:, chroma_subsampling:, upsampling:,
          extra_channel_upsampling: extra_upsampling,
          group_size_shift: group_shift, x_qm_scale: x_qm, b_qm_scale: b_qm, passes:, dc_level: }
      end
      private_class_method :read_core

      def self.read_chroma_subsampling(reader)
        raw_h = [0, 1, 1, 0]
        raw_v = [0, 1, 0, 1]
        modes = Array.new(3) { reader.read(2) }
        max_h = modes.map { raw_h[_1] }.max
        max_v = modes.map { raw_v[_1] }.max
        modes.map { |mode| [max_h - raw_h[mode], max_v - raw_v[mode]] }
      end
      private_class_method :read_chroma_subsampling

      def self.read_extra_upsampling(reader, metadata, colour_upsampling)
        metadata.extra_channels.map do |channel|
          value = Bit::Field.u32(reader, *FRAME_UPSAMPLING_DISTRIBUTION) << channel.dim_shift
          raise CorruptError, "invalid extra-channel upsampling" unless value.between?(colour_upsampling, 8)

          value
        end
      end
      private_class_method :read_extra_upsampling

      def self.read_passes(reader)
        count = Bit::Field.u32(reader, Bit::Field.val(1), Bit::Field.val(2),
                               Bit::Field.val(3), Bit::Field.bits_offset(3, 4))
        return default_passes if count == 1

        downsample_count = Bit::Field.u32(reader, Bit::Field.val(0), Bit::Field.val(1),
                                          Bit::Field.val(2), Bit::Field.bits_offset(1, 3))
        shifts = Array.new(count - 1) { reader.read(2) } << 0
        raise CorruptError, "too many downsampling stages" if downsample_count > count

        downsamples = Array.new(downsample_count) { Bit::Field.u32(reader, *FRAME_UPSAMPLING_DISTRIBUTION) }
        last_passes = Array.new(downsample_count) do
          Bit::Field.u32(reader, Bit::Field.val(0), Bit::Field.val(1), Bit::Field.val(2), Bit::Field.bits(3))
        end
        raise CorruptError, "invalid downsampling order" unless downsamples.each_cons(2).all? { |a, b| b < a }
        unless last_passes.each_cons(2).all? { |a, b| b > a } && last_passes.all? { |pass| pass < count }
          raise CorruptError, "invalid last-pass order"
        end

        Passes.new(count:, shifts:, downsamples:, last_passes:)
      end
      private_class_method :read_passes

      def self.default_passes = Passes.new(count: 1, shifts: [0], downsamples: [], last_passes: [])
      private_class_method :default_passes

      def self.read_geometry(reader, values, image_width, image_height)
        custom = values[:type] != 1 && Bit::Field.read_bool(reader)
        values[:origin_x] = values[:origin_y] = 0
        values[:width] = image_width
        values[:height] = image_height
        return unless custom

        if [0, 3].include?(values[:type])
          values[:origin_x] = Num.unpack_signed(Bit::Field.u32(reader, *FRAME_CROP_DISTRIBUTION))
          values[:origin_y] = Num.unpack_signed(Bit::Field.u32(reader, *FRAME_CROP_DISTRIBUTION))
        end
        values[:width] = Bit::Field.u32(reader, *FRAME_CROP_DISTRIBUTION)
        values[:height] = Bit::Field.u32(reader, *FRAME_CROP_DISTRIBUTION)
        raise CorruptError, "empty frame" unless values[:width].positive? && values[:height].positive?
      end
      private_class_method :read_geometry

      def self.read_compositing(reader, values, metadata, image_width, image_height)
        regular = [0, 3].include?(values[:type])
        partial = values[:origin_x].positive? || values[:origin_y].positive? ||
                  values[:origin_x] + values[:width] < image_width ||
                  values[:origin_y] + values[:height] < image_height
        values[:blend] = regular ? read_blend(reader, metadata.extra_channels.length, partial) : default_blend
        values[:extra_channel_blends] = if regular
                                          metadata.extra_channels.map do
                                            read_blend(reader, metadata.extra_channels.length, partial)
                                          end
                                        else
                                          []
                                        end
        values[:duration] = regular && metadata.animation ? read_duration(reader) : 0
        values[:timecode] = regular && metadata.animation&.have_timecodes ? reader.read(32) : 0
        values[:last] = regular ? Bit::Field.read_bool(reader) : false
        values[:save_as_reference] = values[:type] != 1 && !values[:last] ? reader.read(2) : 0
        can_reference = !values[:last] && values[:type] != 1 &&
                        (values[:duration].zero? || !values[:save_as_reference].zero?)
        may_choose_reference = can_reference && values[:blend].mode.zero? && !partial && regular
        values[:save_before_colour_transform] = if may_choose_reference || values[:type] == 2
                                                  Bit::Field.read_bool(reader)
                                                else
                                                  values[:type] == 1
                                                end
      end
      private_class_method :read_compositing

      def self.read_duration(reader)
        Bit::Field.u32(reader, Bit::Field.val(0), Bit::Field.val(1), Bit::Field.bits(8), Bit::Field.bits(32))
      end
      private_class_method :read_duration

      def self.read_blend(reader, extra_channels, partial)
        mode = Bit::Field.u32(reader, Bit::Field.val(0), Bit::Field.val(1),
                              Bit::Field.val(2), Bit::Field.bits_offset(2, 3))
        raise CorruptError, "invalid blend mode" if mode > 4

        uses_alpha = extra_channels.positive? && [2, 3].include?(mode)
        alpha = if uses_alpha
                  Bit::Field.u32(reader, Bit::Field.val(0), Bit::Field.val(1),
                                 Bit::Field.val(2), Bit::Field.bits_offset(3, 3))
                else
                  0
                end
        raise CorruptError, "invalid blend alpha channel" if alpha >= extra_channels && uses_alpha

        clamp = (uses_alpha || mode == 4) && Bit::Field.read_bool(reader)
        source = mode != 0 || partial ? reader.read(2) : 0
        BlendInfo.new(mode:, alpha_channel: alpha, clamp:, source:)
      end
      private_class_method :read_blend

      def self.default_blend = BlendInfo.new(mode: 0, alpha_channel: 0, clamp: false, source: 0)
      private_class_method :default_blend

      def self.read_loop_filter(reader, encoding)
        return default_loop_filter if Bit::Field.read_bool(reader)

        gaborish = Bit::Field.read_bool(reader)
        weights = if gaborish && Bit::Field.read_bool(reader)
                    Array.new(3) { [Bit::Field.f16(reader), Bit::Field.f16(reader)] }
                  else
                    default_gaborish_weights
                  end
        epf = reader.read(2)
        options = epf.positive? ? read_epf_options(reader, encoding) : default_epf_options
        Bit::Field.skip_extensions(reader)
        LoopFilter.new(gaborish:, gaborish_weights: weights, epf_iterations: epf, **options)
      end
      private_class_method :read_loop_filter

      def self.read_epf_options(reader, encoding)
        values = default_epf_options
        if encoding == :vardct && Bit::Field.read_bool(reader)
          values[:epf_sharpness] = Array.new(8) { Bit::Field.f16(reader) }
        end
        if Bit::Field.read_bool(reader)
          values[:epf_channel_scale] = Array.new(3) { Bit::Field.f16(reader) }
          values[:epf_zero_flush] = Array.new(2) { Bit::Field.f16(reader) }
        end
        if Bit::Field.read_bool(reader)
          values[:epf_quant_mul] = Bit::Field.f16(reader) if encoding == :vardct
          values[:epf_sigma_scale] = Array.new(2) { Bit::Field.f16(reader) }
          values[:epf_border_sad_mul] = Bit::Field.f16(reader)
        end
        values[:epf_sigma_for_modular] = Bit::Field.f16(reader) if encoding == :modular
        values
      end
      private_class_method :read_epf_options

      def self.default_gaborish_weights
        Array.new(3) { [1.1 * 0.104699568, 1.1 * 0.055680538] }
      end
      private_class_method :default_gaborish_weights

      def self.default_epf_options
        { epf_sharpness: Array.new(8) { |index| index / 7.0 }, epf_channel_scale: [40.0, 5.0, 3.5],
          epf_zero_flush: [0.45, 0.6], epf_quant_mul: 0.46, epf_sigma_scale: [0.9, 6.5],
          epf_border_sad_mul: 2.0 / 3, epf_sigma_for_modular: 1.0 }
      end
      private_class_method :default_epf_options

      def self.default_loop_filter
        LoopFilter.new(gaborish: true, gaborish_weights: default_gaborish_weights, epf_iterations: 2,
                       **default_epf_options)
      end
      private_class_method :default_loop_filter

      def self.defaults(metadata, width, height)
        new(type: 0, encoding: :vardct, flags: 0, colour_transform: metadata.xyb_encoded ? :xyb : :none,
            chroma_subsampling: Array.new(3) { [0, 0] },
            upsampling: 1, extra_channel_upsampling: Array.new(metadata.extra_channels.length, 1),
            group_size_shift: 1, x_qm_scale: 3, b_qm_scale: 2, passes: default_passes,
            dc_level: 0, origin_x: 0, origin_y: 0, width:, height:, blend: default_blend,
            extra_channel_blends: Array.new(metadata.extra_channels.length) { default_blend }, duration: 0,
            timecode: 0, last: true, save_as_reference: 0, save_before_colour_transform: false,
            name: "", loop_filter: default_loop_filter)
      end
      private_class_method :defaults
    end
  end
end
