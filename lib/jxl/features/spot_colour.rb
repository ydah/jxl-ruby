# frozen_string_literal: true

module JXL
  module Features
    module SpotColour
      module_function

      def apply(image)
        spots = image.metadata.extra_channels.each_index.select { image.metadata.extra_channels[_1].type == 2 }
        return image if spots.empty?

        colour = image.channels.first(image.num_color_channels).map do |source|
          Plane.new(source.width, source.height).tap { _1.data.replace(source.data) }
        end
        spots.each do |extra_index|
          spot = image.metadata.extra_channels[extra_index].spot_colour
          samples = image.extra_channels[extra_index]
          colour.each_with_index do |plane, channel|
            plane.data.each_index do |pixel|
              mix = spot[3] * samples.data[pixel]
              plane.data[pixel] = (mix * spot[channel]) + ((1.0 - mix) * plane.data[pixel])
            end
          end
        end
        image.with(channels: colour + image.extra_channels)
      end
    end
  end
end
