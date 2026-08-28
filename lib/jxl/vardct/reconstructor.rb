# frozen_string_literal: true

module JXL
  module VarDCT
    module Reconstructor
      QUANT_BIASES = [0.945349926692846, 0.9299455010825141, 0.9500648966626564, 0.145].freeze
      NON_DCT_STRATEGIES = (1..3).to_a.concat((12..17).to_a).freeze

      module_function

      def reconstruct(frame, global, lf_group, pass_group)
        width = Num.ceil_div(frame.width, 8) * 8
        height = Num.ceil_div(frame.height, 8) * 8
        output = Array.new(3) { Plane.new(width, height) }
        pass_group.blocks.each do |block|
          if NON_DCT_STRATEGIES.include?(block.strategy.id)
            raise UnsupportedFeatureError, "#{block.strategy.name} reconstruction"
          end

          pixels = reconstruct_block(frame, global, lf_group, block)
          pixels.each_with_index { |channel, c| blit!(channel, output[c], block.x * 8, block.y * 8) }
        end
        output.map { crop(_1, frame.width, frame.height) }
      end

      def reconstruct_block(frame, global, lf_group, block)
        coefficients = dequantize(frame, global, lf_group, block)
        coefficients.each.map do |canonical|
          physical = from_canonical(canonical, block.strategy.width, block.strategy.height)
          plane_from(JXL::DCT.idct2d(physical, block.strategy.width, block.strategy.height),
                     block.strategy.width, block.strategy.height)
        end
      end
      private_class_method :reconstruct_block

      def dequantize(frame, global, lf_group, block)
        strategy = block.strategy
        scale = global.quantizer.inverse_ac(lf_group.quant_field[block.x, block.y])
        channel_scales = [1.25**(2 - frame.x_qm_scale), 1.0, 1.25**(2 - frame.b_qm_scale)]
        values = block.coefficients.each_with_index.map do |quantized, channel|
          matrix = global.dequant.matrix(strategy, channel)
          quantized.each_with_index.map do |value, index|
            adjust_bias(value, channel) * matrix[index] * scale * channel_scales[channel]
          end
        end
        add_ac_correlation!(values, global.chroma_from_luma, lf_group, block)
        3.times { |channel| add_dc!(values[channel], lf_group.dc[channel], block) }
        values
      end
      private_class_method :dequantize

      def adjust_bias(value, channel)
        return 0.0 if value.zero?
        return value.negative? ? -QUANT_BIASES[channel] : QUANT_BIASES[channel] if value.abs == 1

        value - (QUANT_BIASES[3] / value)
      end
      private_class_method :adjust_bias

      def add_ac_correlation!(values, correlation, lf_group, block)
        tile_x = block.x / 8
        tile_y = block.y / 8
        x_factor = correlation.x_ratio(lf_group.ytox_map[tile_x, tile_y])
        b_factor = correlation.b_ratio(lf_group.ytob_map[tile_x, tile_y])
        values[1].length.times do |index|
          values[0][index] += values[1][index] * x_factor
          values[2][index] += values[1][index] * b_factor
        end
      end
      private_class_method :add_ac_correlation!

      def add_dc!(coefficients, dc, block)
        strategy = block.strategy
        if strategy.blocks_x == 1 && strategy.blocks_y == 1
          coefficients[0] = dc[block.x, block.y]
          return
        end

        samples = Array.new(strategy.blocks_x * strategy.blocks_y) do |index|
          dc[block.x + (index % strategy.blocks_x), block.y + (index / strategy.blocks_x)]
        end
        low = JXL::DCT.dct2d(samples, strategy.blocks_x, strategy.blocks_y)
        strategy.blocks_y.times do |fy|
          strategy.blocks_x.times do |fx|
            value = low[(fy * strategy.blocks_x) + fx]
            value *= JXL::DCT.resample_scale(strategy.blocks_x, strategy.width, fx)
            value *= JXL::DCT.resample_scale(strategy.blocks_y, strategy.height, fy)
            set_canonical!(coefficients, strategy.width, strategy.height, fx, fy, value)
          end
        end
      end
      private_class_method :add_dc!

      def set_canonical!(values, width, height, x, y, value)
        values[width >= height ? (y * width) + x : (x * height) + y] = value
      end
      private_class_method :set_canonical!

      def from_canonical(values, width, height)
        return values if width >= height

        Array.new(values.length) do |index|
          x = index % width
          y = index / width
          values[(x * height) + y]
        end
      end
      private_class_method :from_canonical

      def plane_from(values, width, height)
        Plane.new(width, height).tap { _1.data.replace(values) }
      end
      private_class_method :plane_from

      def blit!(source, target, x, y)
        source.height.times do |row|
          target.data[((y + row) * target.width) + x, source.width] = source.data[row * source.width, source.width]
        end
      end
      private_class_method :blit!

      def crop(source, width, height)
        target = Plane.new(width, height)
        height.times { |y| target.data[y * width, width] = source.data[y * source.width, width] }
        target
      end
      private_class_method :crop
    end
  end
end
