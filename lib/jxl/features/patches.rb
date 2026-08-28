# frozen_string_literal: true

module JXL
  module Features
    PatchReference = Data.define(:frame, :x, :y, :width, :height)
    PatchBlend = Data.define(:mode, :alpha_channel, :clamp)
    Patch = Data.define(:reference, :x, :y, :blends)

    module Patches
      module_function

      def read(reader, width, height, extra_channels, references)
        decoder = Entropy::Decoder.read(reader, 10, distance_multiplier: 0)
        count = decoder.read_uint(0)
        limit = 1024 + (width * height / 4)
        raise ResourceLimitError, "too many patch references" if count > limit

        ref_positions = []
        patches = []
        count.times do
          ref = decoder.read_uint(1)
          source = references[ref]
          raise CorruptError, "invalid patch reference" unless source

          x = decoder.read_uint(3)
          y = decoder.read_uint(3)
          patch_width = decoder.read_uint(2) + 1
          patch_height = decoder.read_uint(2) + 1
          if x + patch_width > source.width || y + patch_height > source.height
            raise CorruptError, "patch exceeds reference frame"
          end

          reference = PatchReference.new(frame: ref, x:, y:, width: patch_width, height: patch_height)
          ref_positions << reference
          read_positions(decoder, patches, reference, width, height, extra_channels, limit)
        end
        decoder.final_state!
        patches.freeze
      end

      def read_positions(decoder, patches, reference, width, height, extra_channels, limit)
        count = decoder.read_uint(7) + 1
        raise ResourceLimitError, "too many patch positions" if patches.length + count > limit

        previous_x = previous_y = 0
        count.times do |index|
          x = index.zero? ? decoder.read_uint(4) : previous_x + Num.unpack_signed(decoder.read_uint(6))
          y = index.zero? ? decoder.read_uint(4) : previous_y + Num.unpack_signed(decoder.read_uint(6))
          if x.negative? || y.negative? || x + reference.width > width || y + reference.height > height
            raise CorruptError, "patch exceeds target frame"
          end

          blends = Array.new(extra_channels + 1) { read_blend(decoder, extra_channels) }
          patches << Patch.new(reference:, x:, y:, blends:)
          previous_x = x
          previous_y = y
        end
      end
      private_class_method :read_positions

      def read_blend(decoder, extra_channels)
        mode = decoder.read_uint(5)
        raise CorruptError, "invalid patch blend mode" unless mode.between?(0, 7)

        uses_alpha = mode.between?(4, 7)
        alpha = uses_alpha && extra_channels > 1 ? decoder.read_uint(8) : 0
        raise CorruptError, "invalid patch alpha channel" if alpha >= extra_channels && uses_alpha

        clamp = (uses_alpha || mode == 3) && !decoder.read_uint(9).zero?
        PatchBlend.new(mode:, alpha_channel: alpha, clamp:)
      end
      private_class_method :read_blend

      def apply(channels, patches, references, metadata)
        return channels if patches.nil? || patches.empty?

        patches.each do |patch|
          source = references.fetch(patch.reference.frame).channels
          patch.reference.height.times do |dy|
            patch.reference.width.times do |dx|
              target_index = ((patch.y + dy) * channels[0].width) + patch.x + dx
              source_index = ((patch.reference.y + dy) * source[0].width) + patch.reference.x + dx
              blend_pixel!(channels, source, target_index, source_index, patch.blends, metadata)
            end
          end
        end
        channels
      end

      def blend_pixel!(background, foreground, target, source, blends, metadata)
        old = background.map { _1.data[target] }
        new = foreground.map { _1.data[source] }
        colour_channels = background.length - metadata.extra_channels.length
        metadata.extra_channels.each_index do |index|
          channel = colour_channels + index
          background[channel].data[target] = blend_value(old[channel], new[channel], blends[1 + index],
                                                         old, new, metadata, colour_channels:, channel:)
        end
        colour_channels.times do |channel|
          background[channel].data[target] = blend_value(old[channel], new[channel], blends[0], old, new, metadata,
                                                         colour_channels:, channel:)
        end
      end
      private_class_method :blend_pixel!

      def blend_value(old, new, info, background, foreground, metadata, colour_channels: 3, channel: nil)
        alpha_index = colour_channels + info.alpha_channel
        alpha = foreground[alpha_index] || 1.0
        case info.mode
        when 0 then old
        when 1 then new
        when 2 then old + new
        when 3 then old * (info.clamp ? Num.clamp(new, 0.0, 1.0) : new)
        when 4 then alpha_blend(old, background[alpha_index], new, alpha, metadata, info,
                                alpha: channel == alpha_index)
        when 5 then alpha_blend(new, alpha, old, background[alpha_index], metadata, info,
                                alpha: channel == alpha_index)
        when 6 then channel == alpha_index ? old : old + (blend_alpha(alpha, info) * new)
        when 7
          channel == alpha_index ? new : new + (blend_alpha(background[alpha_index] || 1.0, info) * old)
        end
      end

      def blend(...) = blend_value(...)
      private_class_method :blend

      def blend_alpha(value, info) = info.clamp ? Num.clamp(value, 0.0, 1.0) : value
      private_class_method :blend_alpha

      def alpha_blend(bottom, bottom_alpha, top, top_alpha, metadata, info, alpha: false)
        bottom_alpha ||= 1.0
        top_alpha = blend_alpha(top_alpha, info)
        output_alpha = bottom_alpha + (top_alpha * (1.0 - bottom_alpha))
        return output_alpha if alpha
        return 0.0 if output_alpha.zero?

        associated = metadata.extra_channels[info.alpha_channel]&.alpha_associated
        if associated
          ((1.0 - top_alpha) * bottom) + top
        else
          (((1.0 - top_alpha) * bottom * bottom_alpha) + (top_alpha * top)) / output_alpha
        end
      end
      private_class_method :alpha_blend
    end
  end
end
