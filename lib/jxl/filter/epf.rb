# frozen_string_literal: true

module JXL
  module Filter
    module EPF
      INV_SIGMA_NUM = -1.17157287525381
      MIN_SIGMA = -3.9052429175127
      PLUS = [[0, 0], [-1, 0], [0, -1], [1, 0], [0, 1]].freeze
      CROSS = [[-1, 0], [0, -1], [0, 1], [1, 0]].freeze
      WIDE = [[-2, 0], [-1, -1], [-1, 0], [-1, 1], [0, -2], [0, -1],
              [0, 1], [0, 2], [1, -1], [1, 0], [1, 1], [2, 0]].freeze

      module_function

      def apply(channels, loop_filter, global, lf_group)
        return channels if loop_filter.epf_iterations.zero?

        sigma = sigma_map(loop_filter, global, lf_group)
        apply_filter(channels, sigma, loop_filter)
      end

      def apply_modular(channels, loop_filter)
        return channels if loop_filter.epf_iterations.zero?

        sigma = Plane.new(Num.ceil_div(channels.first.width, 8), Num.ceil_div(channels.first.height, 8),
                          INV_SIGMA_NUM / loop_filter.epf_sigma_for_modular)
        apply_filter(channels, sigma, loop_filter)
      end

      def apply_filter(channels, sigma, loop_filter)
        output = channels
        output = filter(output, sigma, loop_filter, WIDE, PLUS, loop_filter.epf_sigma_scale[0]) \
          if loop_filter.epf_iterations >= 3
        output = filter(output, sigma, loop_filter, CROSS, PLUS, 1.0) if loop_filter.epf_iterations >= 1
        if loop_filter.epf_iterations >= 2
          output = filter(output, sigma, loop_filter, CROSS, [[0, 0]], loop_filter.epf_sigma_scale[1])
        end
        output
      end
      private_class_method :apply_filter

      def sigma_map(loop_filter, global, lf_group)
        width = lf_group.quant_field.width
        height = lf_group.quant_field.height
        output = Plane.new(width, height)
        height.times do |y|
          width.times do |x|
            index = (y * width) + x
            next unless lf_group.strategy_first[index]

            strategy = lf_group.strategies[index]
            quant = lf_group.quant_field[x, y]
            base = loop_filter.epf_quant_mul / (global.quantizer.scale * quant * INV_SIGMA_NUM)
            strategy.blocks_y.times do |dy|
              strategy.blocks_x.times do |dx|
                sharpness = lf_group.sharpness[x + dx, y + dy]
                value = [base * loop_filter.epf_sharpness[sharpness], -1e-4].min
                output[x + dx, y + dy] = 1.0 / value
              end
            end
          end
        end
        output
      end

      def filter(channels, sigma, loop_filter, neighbours, patch, sigma_scale) # rubocop:disable Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity
        sources = channels.first(3)
        grayscale = sources[0].equal?(sources[1]) && sources[0].equal?(sources[2])
        filtered_sources = grayscale ? sources.first(1) : sources
        scales = grayscale ? [loop_filter.epf_channel_scale.sum] : loop_filter.epf_channel_scale
        outputs = filtered_sources.map { Plane.new(_1.width, _1.height) }
        sources[0].height.times do |y|
          sources[0].width.times do |x|
            inv_sigma = sigma[x / 8, y / 8]
            if inv_sigma < MIN_SIGMA
              outputs.each_index { |c| outputs[c][x, y] = filtered_sources[c][x, y] }
              next
            end

            border = [x % 8, y % 8].any? { _1.zero? || _1 == 7 }
            multiplier = 1.65 * sigma_scale
            multiplier *= loop_filter.epf_border_sad_mul if border
            weighted = filtered_sources.map { _1[x, y] }
            total = 1.0
            neighbours.each do |dx, dy|
              sad = patch_sad(filtered_sources, x, y, dx, dy, patch, scales)
              weight = [1.0 + (sad * inv_sigma * multiplier), 0.0].max
              total += weight
              weighted.each_index { |c| weighted[c] += weight * sample(filtered_sources[c], x + dx, y + dy) }
            end
            outputs.each_index { |c| outputs[c][x, y] = weighted[c] / total }
          end
        end
        (grayscale ? Array.new(3, outputs.first) : outputs) + channels.drop(3)
      end
      private_class_method :filter

      def patch_sad(channels, x, y, dx, dy, patch, scales)
        channels.each_with_index.sum do |plane, channel|
          patch.sum do |px, py|
            (sample(plane, x + px, y + py) - sample(plane, x + dx + px, y + dy + py)).abs
          end * scales[channel]
        end
      end
      private_class_method :patch_sad

      def sample(plane, x, y) = plane[mirror(x, plane.width), mirror(y, plane.height)]
      private_class_method :sample

      def mirror(value, size)
        return 0 if size == 1

        value %= 2 * size
        value < size ? value : (2 * size) - value - 1
      end
      private_class_method :mirror
    end
  end
end
