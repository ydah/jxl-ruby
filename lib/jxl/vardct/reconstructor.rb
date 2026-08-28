# frozen_string_literal: true

module JXL
  module VarDCT
    module Reconstructor
      QUANT_BIASES = [0.945349926692846, 0.9299455010825141, 0.9500648966626564, 0.145].freeze
      AFV_BASIS_PATH = File.join(__dir__, "afv_basis.bin")

      module_function

      def reconstruct(frame, global, lf_group, pass_group, quant_biases: QUANT_BIASES)
        width = frame.blocks_width * 8
        height = frame.blocks_height * 8
        output = frame.chroma_subsampling.map { |hshift, vshift| Plane.new(width >> hshift, height >> vshift) }
        pass_group.blocks.each do |block|
          pixels = reconstruct_block(frame, global, lf_group, block, quant_biases)
          pixels.each_with_index do |channel, c|
            hshift, vshift = frame.chroma_subsampling[c]
            next unless block.x.nobits?((1 << hshift) - 1) && block.y.nobits?((1 << vshift) - 1)

            blit!(channel, output[c], (block.x >> hshift) * 8, (block.y >> vshift) * 8)
          end
        end
        output.each_with_index.map do |plane, channel|
          hshift, vshift = frame.chroma_subsampling[channel]
          crop(plane, Num.ceil_div(frame.encoded_width, 1 << hshift),
               Num.ceil_div(frame.encoded_height, 1 << vshift))
        end
      end

      def reconstruct_block(frame, global, lf_group, block, quant_biases)
        coefficients = dequantize(frame, global, lf_group, block, quant_biases)
        coefficients.each.map do |canonical|
          plane_from(transform(canonical, block.strategy), block.strategy.width, block.strategy.height)
        end
      end
      private_class_method :reconstruct_block

      def transform(coefficients, strategy)
        return identity(coefficients) if strategy.id == 1
        return dct2x2(coefficients) if strategy.id == 2
        return dct4x4(coefficients) if strategy.id == 3
        return dct4x8(coefficients, vertical: true) if strategy.id == 12
        return dct4x8(coefficients, vertical: false) if strategy.id == 13
        return afv(coefficients, strategy.id - 14) if strategy.id.between?(14, 17)

        physical = from_canonical(coefficients, strategy.width, strategy.height)
        JXL::DCT.idct2d(physical, strategy.width, strategy.height)
      end
      private_class_method :transform

      def identity(coefficients)
        output = Array.new(64, 0.0)
        dcs = hadamard4(coefficients[0], coefficients[1], coefficients[8], coefficients[9])
        2.times do |y|
          2.times do |x|
            dc = dcs[(y * 2) + x]
            residuals = Array.new(4) do |iy|
              Array.new(4) { |ix| coefficients[((y + (iy * 2)) * 8) + x + (ix * 2)] }
            end
            center = dc - ((residuals.flatten.sum - residuals[0][0]) / 16.0)
            4.times do |iy|
              4.times { |ix| output[((((y * 4) + iy) * 8) + (x * 4)) + ix] = residuals[iy][ix] + center }
            end
            output[(((((y * 4) + 1) * 8) + (x * 4)) + 1)] = center
            output[(y * 4 * 8) + (x * 4)] = coefficients[((y + 2) * 8) + x + 2] + center
          end
        end
        output
      end
      private_class_method :identity

      def dct2x2(coefficients)
        values = coefficients.dup
        [2, 4, 8].each do |size|
          half = size / 2
          output = values.dup
          half.times do |y|
            half.times do |x|
              transformed = hadamard4(values[(y * 8) + x], values[(y * 8) + half + x],
                                      values[((y + half) * 8) + x], values[((y + half) * 8) + half + x])
              transformed.each_with_index do |value, index|
                output[(((((y * 2) + (index / 2)) * 8) + (x * 2)) + (index % 2))] = value
              end
            end
          end
          values = output
        end
        values
      end
      private_class_method :dct2x2

      def dct4x4(coefficients)
        output = Array.new(64, 0.0)
        dcs = hadamard4(coefficients[0], coefficients[1], coefficients[8], coefficients[9])
        2.times do |y|
          2.times do |x|
            block = Array.new(16, 0.0)
            block[0] = dcs[(y * 2) + x]
            4.times do |iy|
              4.times do |ix|
                next if ix.zero? && iy.zero?

                block[(iy * 4) + ix] = coefficients[((y + (iy * 2)) * 8) + x + (ix * 2)]
              end
            end
            blit_values!(JXL::DCT.idct2d(from_canonical(block, 4, 4), 4, 4),
                         output, 4, 4, 8, x * 4, y * 4)
          end
        end
        output
      end
      private_class_method :dct4x4

      def dct4x8(coefficients, vertical:)
        output = Array.new(64, 0.0)
        dcs = [coefficients[0] + coefficients[8], coefficients[0] - coefficients[8]]
        2.times do |part|
          block = Array.new(32, 0.0)
          block[0] = dcs[part]
          4.times do |iy|
            8.times do |ix|
              next if ix.zero? && iy.zero?

              block[(iy * 8) + ix] = coefficients[((part + (iy * 2)) * 8) + ix]
            end
          end
          pixels = JXL::DCT.idct2d(block, 8, 4)
          if vertical
            blit_values!(pixels, output, 8, 4, 8, 0, part * 4)
          else
            transposed = Array.new(32) { |index| pixels[((index % 4) * 8) + (index / 4)] }
            blit_values!(transposed, output, 4, 8, 8, part * 4, 0)
          end
        end
        output
      end
      private_class_method :dct4x8

      def afv(coefficients, kind)
        output = Array.new(64, 0.0)
        corner_x = kind & 1
        corner_y = kind / 2
        dcs = [(coefficients[0] + coefficients[8] + coefficients[1]) * 4.0,
               coefficients[0] + coefficients[8] - coefficients[1], coefficients[0] - coefficients[8]]
        corner_coefficients = Array.new(16) do |index|
          index.zero? ? dcs[0] : coefficients[((index / 4) * 16) + ((index % 4) * 2)]
        end
        corner = Array.new(16) do |pixel|
          16.times.sum { |coefficient| corner_coefficients[coefficient] * afv_basis[(coefficient * 16) + pixel] }
        end
        4.times do |y|
          4.times do |x|
            source_x = corner_x == 1 ? 3 - x : x
            source_y = corner_y == 1 ? 3 - y : y
            output[((y + (corner_y * 4)) * 8) + (corner_x * 4) + x] = corner[(source_y * 4) + source_x]
          end
        end

        side = Array.new(16, 0.0)
        side[0] = dcs[1]
        4.times do |y|
          4.times do |x|
            side[(y * 4) + x] = coefficients[(y * 16) + (x * 2) + 1] unless x.zero? && y.zero?
          end
        end
        blit_values!(JXL::DCT.idct2d(from_canonical(side, 4, 4), 4, 4),
                     output, 4, 4, 8, corner_x == 1 ? 0 : 4, corner_y * 4)

        opposite = Array.new(32, 0.0)
        opposite[0] = dcs[2]
        4.times do |y|
          8.times do |x|
            opposite[(y * 8) + x] = coefficients[((1 + (y * 2)) * 8) + x] unless x.zero? && y.zero?
          end
        end
        blit_values!(JXL::DCT.idct2d(opposite, 8, 4), output, 8, 4, 8, 0, corner_y == 1 ? 0 : 4)
        output
      end
      private_class_method :afv

      def afv_basis = @afv_basis ||= File.binread(AFV_BASIS_PATH).unpack("e*").freeze
      private_class_method :afv_basis

      def hadamard4(a, b, c, d) = [a + b + c + d, a + b - c - d, a - b + c - d, a - b - c + d]
      private_class_method :hadamard4

      def blit_values!(source, target, width, height, stride, x, y)
        height.times { |row| target[((y + row) * stride) + x, width] = source[row * width, width] }
      end
      private_class_method :blit_values!

      def dequantize(frame, global, lf_group, block, quant_biases)
        strategy = block.strategy
        scale = global.quantizer.inverse_ac(lf_group.quant_field[block.x, block.y])
        channel_scales = [1.25**(2 - frame.x_qm_scale), 1.0, 1.25**(2 - frame.b_qm_scale)]
        values = block.coefficients.each_with_index.map do |quantized, channel|
          matrix = global.dequant.matrix(strategy, channel)
          quantized.each_with_index.map do |value, index|
            adjust_bias(value, channel, quant_biases) * matrix[index] * scale * channel_scales[channel]
          end
        end
        if frame.max_hshift.zero? && frame.max_vshift.zero?
          add_ac_correlation!(values, global.chroma_from_luma, lf_group, block)
        end
        3.times do |channel|
          hshift, vshift = frame.chroma_subsampling[channel]
          add_dc!(values[channel], lf_group.dc[channel], block, hshift, vshift)
        end
        values
      end
      private_class_method :dequantize

      def adjust_bias(value, channel, biases)
        return 0.0 if value.zero?
        return value.negative? ? -biases[channel] : biases[channel] if value.abs == 1

        value - (biases[3] / value)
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

      def add_dc!(coefficients, dc, block, hshift = 0, vshift = 0)
        strategy = block.strategy
        block_x = block.x >> hshift
        block_y = block.y >> vshift
        if strategy.blocks_x == 1 && strategy.blocks_y == 1
          coefficients[0] = dc[block_x, block_y]
          return
        end

        samples = Array.new(strategy.blocks_x * strategy.blocks_y) do |index|
          dc[block_x + (index % strategy.blocks_x), block_y + (index / strategy.blocks_x)]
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
        values[width > height ? (y * width) + x : (x * height) + y] = value
      end
      private_class_method :set_canonical!

      def from_canonical(values, width, height)
        return values if width > height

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
