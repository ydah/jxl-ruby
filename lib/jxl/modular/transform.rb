# frozen_string_literal: true

module JXL
  module Modular
    module TransformOps
      module_function

      DELTAS = [
        [0, 0, 0], [4, 4, 4], [11, 0, 0], [0, 0, -13], [0, -12, 0], [-10, -10, -10],
        [-18, -18, -18], [-27, -27, -27], [-18, -18, 0], [0, 0, -32], [-32, 0, 0], [-37, -37, -37],
        [0, -32, -32], [24, 24, 45], [50, 50, 50], [-45, -24, -24], [-24, -45, -45], [0, -24, -24],
        [-34, -34, 0], [-24, 0, -24], [-45, -45, -24], [64, 64, 64], [-32, 0, -32], [0, -32, 0],
        [-32, 0, 32], [-24, -45, -24], [45, 24, 45], [24, -24, -45], [-45, -24, 24], [80, 80, 80],
        [64, 0, 0], [0, 0, -64], [0, -64, -64], [-24, -24, 45], [96, 96, 96], [64, 64, 0],
        [45, -24, -24], [34, -34, 0], [112, 112, 112], [24, -45, -45], [45, 45, -24], [0, -32, 32],
        [24, -24, 45], [0, 96, 96], [45, -24, 24], [24, -45, -24], [-24, -45, 24], [0, -64, 0],
        [96, 0, 0], [128, 128, 128], [64, 0, 64], [144, 144, 144], [96, 96, 0], [-36, -36, 36],
        [45, -24, -45], [45, -45, -24], [0, 0, -96], [0, 128, 128], [0, 96, 0], [45, 24, -45],
        [-128, 0, 0], [24, -45, 24], [-45, 24, -45], [64, 0, -64], [64, -64, -64], [96, 0, 96],
        [45, -45, 24], [24, 45, -45], [64, 64, -64], [128, 128, 0], [0, 0, -128], [-24, 45, -45]
      ].freeze

      def encoded_shapes(width, height, count, transforms)
        shapes = Array.new(count) { [width, height] }
        shifts = Array.new(count) { [0, 0] }
        encoded_shapes_for(shapes, transforms, shifts:)
      end

      def encoded_shapes_for(shapes, transforms, shifts: Array.new(shapes.length) { [0, 0] }, meta: 0)
        transforms.each do |transform|
          case transform.id
          when 0 then validate_range!(shapes, transform.begin_channel, 3)
          when 1 then meta = meta_palette!(shapes, shifts, meta, transform)
          when 2 then meta = meta_squeeze!(shapes, shifts, meta, transform)
          end
        end
        [shapes, meta, shifts]
      end

      def inverse!(channels, transform, weighted_header, bit_depth)
        case transform.id
        when 1 then inverse_palette!(channels, transform, weighted_header, bit_depth)
        when 2 then inverse_squeeze!(channels, transform.squeezes)
        end
      end

      def meta_palette!(shapes, shifts, meta, transform)
        validate_range!(shapes, transform.begin_channel, transform.num_channels)
        base = shapes.fetch(transform.begin_channel)
        transform.num_channels.times do |i|
          raise CorruptError, "palette channel dimensions differ" unless shapes[transform.begin_channel + i] == base
        end
        shapes.slice!(transform.begin_channel + 1, transform.num_channels - 1)
        shifts.slice!(transform.begin_channel + 1, transform.num_channels - 1)
        shapes.unshift([transform.num_colors + transform.num_deltas, transform.num_channels])
        shifts.unshift([-1, -1])
        transform.begin_channel >= meta ? meta + 1 : meta + 2 - transform.num_channels
      end
      private_class_method :meta_palette!

      def meta_squeeze!(shapes, shifts, meta, transform)
        transform.squeezes.replace(default_squeezes(shapes, meta)) if transform.squeezes.empty?
        transform.squeezes.each do |squeeze|
          validate_range!(shapes, squeeze.begin_channel, squeeze.num_channels)
          finish = squeeze.begin_channel + squeeze.num_channels - 1
          offset = squeeze.in_place ? finish + 1 : shapes.length
          squeeze.num_channels.times do |i|
            width, height = shapes.fetch(squeeze.begin_channel + i)
            hshift, vshift = shifts.fetch(squeeze.begin_channel + i)
            average = squeeze.horizontal ? [(width + 1) / 2, height] : [width, (height + 1) / 2]
            residual = squeeze.horizontal ? [width / 2, height] : [width, height / 2]
            hshift += 1 if squeeze.horizontal && hshift >= 0
            vshift += 1 if !squeeze.horizontal && vshift >= 0
            shapes[squeeze.begin_channel + i] = average
            shifts[squeeze.begin_channel + i] = [hshift, vshift]
            shapes.insert(offset + i, residual)
            shifts.insert(offset + i, [hshift, vshift])
          end
          meta += squeeze.num_channels if squeeze.begin_channel < meta
        end
        meta
      end
      private_class_method :meta_squeeze!

      def default_squeezes(shapes, meta)
        count = shapes.length - meta
        width, height = shapes.fetch(meta)
        result = []
        if count > 2 && shapes[meta + 1] == [width, height]
          result << Squeeze.new(horizontal: true, in_place: false, begin_channel: meta + 1, num_channels: 2)
          result << Squeeze.new(horizontal: false, in_place: false, begin_channel: meta + 1, num_channels: 2)
        end
        params = { in_place: true, begin_channel: meta, num_channels: count }
        if width <= height && height > 8
          result << Squeeze.new(horizontal: false, **params)
          height = (height + 1) / 2
        end
        while width > 8 || height > 8
          if width > 8
            result << Squeeze.new(horizontal: true, **params)
            width = (width + 1) / 2
          end
          if height > 8
            result << Squeeze.new(horizontal: false, **params)
            height = (height + 1) / 2
          end
        end
        result
      end
      private_class_method :default_squeezes

      def inverse_palette!(channels, transform, weighted_header, bit_depth)
        palette = channels.fetch(0)
        index = channels.fetch(transform.begin_channel + 1)
        outputs = Array.new(transform.num_channels) { Plane.new(index.width, index.height) }
        outputs.each_with_index do |output, channel|
          weighted = Weighted.new(weighted_header, output.width) if transform.predictor == 6
          output.height.times do |y|
            output.width.times do |x|
              palette_index = index[x, y]
              value = palette_value(palette, palette_index, channel, [bit_depth, 24].min)
              if palette_index < transform.num_deltas
                guess = weighted&.predict(output, x, y) || Predictor.predict(transform.predictor, output, x, y)
                value += guess
              end
              output[x, y] = value
              weighted&.update(value, x)
            end
          end
        end
        channels[transform.begin_channel + 1] = outputs.shift
        channels.insert(transform.begin_channel + 2, *outputs)
        channels.shift
      end
      private_class_method :inverse_palette!

      def palette_value(palette, index, channel, bit_depth)
        if index.negative?
          entry = -(index + 1) % (1 + (2 * (DELTAS.length - 1)))
          value = DELTAS[(entry + 1) >> 1].fetch(channel, 0) * (entry.odd? ? 1 : -1)
          return bit_depth > 8 ? value << (bit_depth - 8) : value
        end
        if index >= palette.width + 64
          value = (index - palette.width - 64) / (5**channel) % 5
          return (value * ((1 << bit_depth) - 1)) >> 2 if channel < 3
        elsif index >= palette.width
          return 0 if channel >= 3

          value = ((index - palette.width) >> (channel * 2)) & 3
          return ((value * ((1 << bit_depth) - 1)) >> 2) + (1 << [bit_depth - 3, 0].max)
        end
        palette[index, channel]
      end
      private_class_method :palette_value

      def inverse_squeeze!(channels, squeezes)
        squeezes.reverse_each do |squeeze|
          finish = squeeze.begin_channel + squeeze.num_channels - 1
          offset = squeeze.in_place ? finish + 1 : channels.length + squeeze.begin_channel - finish - 1
          squeeze.num_channels.times do |i|
            channel = squeeze.begin_channel + i
            channels[channel] = unsqueeze(channels.fetch(channel), channels.fetch(offset + i), squeeze.horizontal)
          end
          channels.slice!(offset, squeeze.num_channels)
        end
      end
      private_class_method :inverse_squeeze!

      def unsqueeze(average, residual, horizontal)
        output = Plane.new(horizontal ? average.width + residual.width : average.width,
                           horizontal ? average.height : average.height + residual.height)
        horizontal ? unsqueeze_horizontal!(output, average, residual) : unsqueeze_vertical!(output, average, residual)
        output
      end
      private_class_method :unsqueeze

      def unsqueeze_horizontal!(output, average, residual)
        average.height.times do |y|
          residual.width.times do |x|
            avg = average[x, y]
            following = x + 1 < average.width ? average[x + 1, y] : avg
            tendency = smooth_tendency(x.zero? ? avg : output[(x * 2) - 1, y], avg, following)
            diff = residual[x, y] + tendency
            first = avg + Num.cdiv(diff, 2)
            output[x * 2, y] = first
            output[(x * 2) + 1, y] = first - diff
          end
          output[output.width - 1, y] = average[average.width - 1, y] if output.width.odd?
        end
      end
      private_class_method :unsqueeze_horizontal!

      def unsqueeze_vertical!(output, average, residual)
        residual.height.times do |y|
          average.width.times do |x|
            avg = average[x, y]
            following = y + 1 < average.height ? average[x, y + 1] : avg
            tendency = smooth_tendency(y.zero? ? avg : output[x, (y * 2) - 1], avg, following)
            diff = residual[x, y] + tendency
            first = avg + Num.cdiv(diff, 2)
            output[x, y * 2] = first
            output[x, (y * 2) + 1] = first - diff
          end
        end
        return unless output.height.odd?

        average.width.times { |x| output[x, output.height - 1] = average[x, average.height - 1] }
      end
      private_class_method :unsqueeze_vertical!

      def smooth_tendency(previous, average, following)
        if average.between?(following, previous)
          diff = Num.cdiv((4 * previous) - (3 * following) - average + 6, 12)
          diff = (2 * (previous - average)) + 1 if diff - (diff & 1) > 2 * (previous - average)
          diff = 2 * (average - following) if diff + (diff & 1) > 2 * (average - following)
          diff
        elsif average.between?(previous, following)
          diff = Num.cdiv((4 * previous) - (3 * following) - average - 6, 12)
          diff = (2 * (previous - average)) - 1 if diff + (diff & 1) < 2 * (previous - average)
          diff = 2 * (average - following) if diff - (diff & 1) < 2 * (average - following)
          diff
        else
          0
        end
      end
      private_class_method :smooth_tendency

      def validate_range!(channels, first, count)
        valid = first && count.positive? && first + count <= channels.length
        raise CorruptError, "transform channel range" unless valid
      end
      private_class_method :validate_range!
    end
  end
end
