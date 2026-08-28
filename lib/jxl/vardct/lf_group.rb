# frozen_string_literal: true

module JXL
  module VarDCT
    LFGroup = Data.define(:dc, :quant_dc, :strategies, :strategy_first, :quant_field, :sharpness,
                          :ytox_map, :ytob_map, :used_strategies) do
      def self.read(reader, frame, metadata, global)
        width = frame.blocks_width
        height = frame.blocks_height
        extra_precision = reader.read(2)
        shifts = [frame.chroma_subsampling[1], frame.chroma_subsampling[0], frame.chroma_subsampling[2]]
        shapes = shifts.map { |hshift, vshift| [width >> hshift, height >> vshift] }
        dc_result = Modular::Stream.decode(reader, shapes,
                                           state: global.modular_state, stream_id: 1, metadata:)
        dc, quant_dc = dequantize_dc(dc_result.channels, global, extra_precision, frame)
        metadata_result = read_metadata(reader, width, height, metadata, global.modular_state)
        build(dc, quant_dc, metadata_result.channels, width, height)
      end

      def self.dequantize_dc(channels, global, extra_precision, frame)
        steps = global.quantizer.dc_steps(global.dequant).map { _1 / (1 << extra_precision) }
        factors = global.chroma_from_luma.dc_factors
        output = [channels[1], channels[0], channels[2]].map { Plane.new(_1.width, _1.height) }
        unless frame.max_hshift.zero? && frame.max_vshift.zero?
          channels[0].data.each_index { |index| output[1].data[index] = channels[0].data[index] * steps[1] }
          channels[1].data.each_index { |index| output[0].data[index] = channels[1].data[index] * steps[0] }
          channels[2].data.each_index { |index| output[2].data[index] = channels[2].data[index] * steps[2] }
          return [output, dc_contexts(channels, global.block_context_map, frame)]
        end

        channels[0].data.length.times do |index|
          y = channels[0].data[index] * steps[1]
          output[1].data[index] = y
          output[0].data[index] = (channels[1].data[index] * steps[0]) + (y * factors[0])
          output[2].data[index] = (channels[2].data[index] * steps[2]) + (y * factors[2])
        end
        [output, dc_contexts(channels, global.block_context_map, frame)]
      end
      private_class_method :dequantize_dc

      def self.dc_contexts(channels, map, frame)
        plane = Plane.new(channels[0].width, channels[0].height)
        return plane if map.num_dc_contexts == 1

        plane.data.length.times do |index|
          x = index % plane.width
          y = index / plane.width
          buckets = [channels[1], channels[0], channels[2]].each_with_index.map do |channel, c|
            hshift, vshift = frame.chroma_subsampling[c]
            value = channel[x >> hshift, y >> vshift]
            map.dc_thresholds[c].count { value > _1 }
          end
          plane.data[index] = (((buckets[0] * (map.dc_thresholds[2].length + 1)) + buckets[2]) *
                               (map.dc_thresholds[1].length + 1)) + buckets[1]
        end
        plane
      end
      private_class_method :dc_contexts

      def self.read_metadata(reader, width, height, metadata, state)
        count = reader.read(((width * height) - 1).bit_length) + 1
        shapes = [[Num.ceil_div(width, 8), Num.ceil_div(height, 8)],
                  [Num.ceil_div(width, 8), Num.ceil_div(height, 8)], [count, 2], [width, height]]
        Modular::Stream.decode(reader, shapes, state:, stream_id: 3, metadata:)
      end
      private_class_method :read_metadata

      def self.build(dc, quant_dc, channels, width, height)
        strategies = Array.new(width * height)
        strategy_first = Array.new(width * height, false)
        quant_field = Plane.new(width, height)
        index = 0
        height.times do |y|
          width.times do |x|
            next if strategies[(y * width) + x]

            strategy = AcStrategy[channels[2][index, 0]]
            place_strategy!(strategies, width, height, x, y, strategy)
            strategy_first[(y * width) + x] = true
            quant_field[x, y] = 1 + Num.clamp(channels[2][index, 1], 0, 255)
            index += 1
          end
        end
        raise CorruptError, "invalid AC metadata count" unless index == channels[2].width
        raise CorruptError, "invalid EPF sharpness" unless channels[3].data.all? { _1.between?(0, 7) }

        new(dc:, quant_dc:, strategies:, strategy_first:, quant_field:, sharpness: channels[3],
            ytox_map: channels[0], ytob_map: channels[1],
            used_strategies: strategies.compact.map(&:id).uniq.sort.freeze)
      end
      private_class_method :build

      def self.place_strategy!(grid, width, height, x, y, strategy)
        if x + strategy.blocks_x > width || y + strategy.blocks_y > height
          raise CorruptError, "AC strategy exceeds group bounds"
        end

        strategy.blocks_y.times do |dy|
          strategy.blocks_x.times do |dx|
            index = ((y + dy) * width) + x + dx
            raise CorruptError, "overlapping AC strategies" if grid[index]

            grid[index] = strategy
          end
        end
      end
      private_class_method :place_strategy!
    end
  end
end
