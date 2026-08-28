# frozen_string_literal: true

module JXL
  module Render
    module Blender
      MODES = [1, 2, 4, 6, 3].freeze

      module_function

      def compose(foreground, frame, references, width, height)
        colour_channels = foreground.channels.length - foreground.metadata.extra_channels.length
        infos = Array.new(colour_channels, frame.blend) + frame.extra_channel_blends
        background = infos.each_with_index.map do |info, channel|
          source = references[info.source]&.channels&.[](channel)
          copy_plane(source, width, height)
        end
        blends = infos.map do |info|
          Features::PatchBlend.new(mode: MODES.fetch(info.mode), alpha_channel: info.alpha_channel,
                                   clamp: info.clamp)
        end
        composite_region!(background, foreground.channels, blends, foreground.metadata,
                          frame.origin_x, frame.origin_y, colour_channels)
        Image.new(width:, height:, channels: background, metadata: foreground.metadata)
      end

      def copy_plane(source, width, height)
        output = Plane.new(width, height, 0.0)
        return output unless source

        rows = [height, source.height].min
        columns = [width, source.width].min
        rows.times { |y| output.data[y * width, columns] = source.data[y * source.width, columns] }
        output
      end
      private_class_method :copy_plane

      def composite_region!(background, foreground, blends, metadata, origin_x, origin_y, colour_channels)
        foreground.first.height.times do |y|
          target_y = origin_y + y
          next unless target_y.between?(0, background.first.height - 1)

          foreground.first.width.times do |x|
            target_x = origin_x + x
            next unless target_x.between?(0, background.first.width - 1)

            target = (target_y * background.first.width) + target_x
            source = (y * foreground.first.width) + x
            old = background.map { _1.data[target] }
            new = foreground.map { _1.data[source] }
            blends.each_index.reverse_each do |channel|
              background[channel].data[target] = Features::Patches.blend_value(
                old[channel], new[channel], blends[channel], old, new, metadata, colour_channels:, channel:
              )
            end
          end
        end
      end
      private_class_method :composite_region!
    end
  end
end
