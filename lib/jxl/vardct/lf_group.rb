# frozen_string_literal: true

module JXL
  module VarDCT
    LFGroup = Data.define(:dc, :quant_dc, :strategies, :strategy_first, :quant_field, :sharpness,
                          :ytox_map, :ytob_map, :used_strategies, :x, :y) do
      def self.read(reader, frame, metadata, global, group_index: 0, group_count: 1, dc_frame: nil)
        group_dim = 128 << frame.group_size_shift
        groups_x = Num.ceil_div(frame.blocks_width, group_dim)
        x = (group_index % groups_x) * group_dim
        y = (group_index / groups_x) * group_dim
        width = [group_dim, frame.blocks_width - x].min
        height = [group_dim, frame.blocks_height - y].min
        dc, quant_dc = if frame.flags.anybits?(32)
                         dc_from_frame(dc_frame, frame, width, height, x, y)
                       else
                         read_dc(reader, frame, metadata, global, group_index, width, height)
                       end
        if global.modular_group
          Modular::Decoder.decode_grouped_dc!(reader, global.modular_group,
                                              group_index:, groups_x:, stream_id: 1 + group_count + group_index)
        end
        stream_id = 1 + (2 * group_count) + group_index
        metadata_result = read_metadata(reader, width, height, metadata, global.modular_state, stream_id)
        build(dc, quant_dc, metadata_result.channels, width, height, x, y)
      end

      def self.read_dc(reader, frame, metadata, global, group_index, width, height)
        extra_precision = reader.read(2)
        shifts = [frame.chroma_subsampling[1], frame.chroma_subsampling[0], frame.chroma_subsampling[2]]
        shapes = shifts.map { |hshift, vshift| [width >> hshift, height >> vshift] }
        result = Modular::Stream.decode(reader, shapes,
                                        state: global.modular_state, stream_id: 1 + group_index, metadata:)
        dequantize_dc(result.channels, global, extra_precision, frame)
      end
      private_class_method :read_dc

      def self.dc_from_frame(image, frame, width, height, x, y)
        raise CorruptError, "missing progressive DC frame" unless image

        channels = image.channels.first(3)
        raise CorruptError, "invalid progressive DC frame" unless channels.length == 3

        dc = frame.chroma_subsampling.map.with_index do |(hshift, vshift), channel|
          source = channels.fetch(channel)
          plane = Plane.new(width >> hshift, height >> vshift)
          plane.height.times do |row|
            source_x = x >> hshift
            source_y = (y >> vshift) + row
            plane.data[row * plane.width, plane.width] = source.data[(source_y * source.width) + source_x, plane.width]
          end
          plane
        end
        [dc, Plane.new(width, height)]
      end
      private_class_method :dc_from_frame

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

      def self.read_metadata(reader, width, height, metadata, state, stream_id)
        count = reader.read(((width * height) - 1).bit_length) + 1
        shapes = [[Num.ceil_div(width, 8), Num.ceil_div(height, 8)],
                  [Num.ceil_div(width, 8), Num.ceil_div(height, 8)], [count, 2], [width, height]]
        Modular::Stream.decode(reader, shapes, state:, stream_id:, metadata:)
      end
      private_class_method :read_metadata

      def self.build(dc, quant_dc, channels, width, height, x = 0, y = 0)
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
            used_strategies: strategies.compact.map(&:id).uniq.sort.freeze, x:, y:)
      end
      private_class_method :build

      def self.merge(groups, frame)
        return groups.first if groups.one?

        width = frame.blocks_width
        height = frame.blocks_height
        dc = frame.chroma_subsampling.map do |hshift, vshift|
          Plane.new(width >> hshift, height >> vshift)
        end
        quant_dc = Plane.new(width, height)
        strategies = Array.new(width * height)
        strategy_first = Array.new(width * height, false)
        quant_field = Plane.new(width, height)
        sharpness = Plane.new(width, height)
        ytox_map = Plane.new(Num.ceil_div(width, 8), Num.ceil_div(height, 8))
        ytob_map = Plane.new(ytox_map.width, ytox_map.height)
        groups.each do |group|
          group.dc.each_with_index do |plane, channel|
            hshift, vshift = frame.chroma_subsampling[channel]
            blit_plane!(plane, dc[channel], group.x >> hshift, group.y >> vshift)
          end
          blit_plane!(group.quant_dc, quant_dc, group.x, group.y)
          blit_plane!(group.quant_field, quant_field, group.x, group.y)
          blit_plane!(group.sharpness, sharpness, group.x, group.y)
          blit_plane!(group.ytox_map, ytox_map, group.x / 8, group.y / 8)
          blit_plane!(group.ytob_map, ytob_map, group.x / 8, group.y / 8)
          group.strategies.each_with_index do |strategy, index|
            local_x = index % group.quant_field.width
            local_y = index / group.quant_field.width
            target = ((group.y + local_y) * width) + group.x + local_x
            strategies[target] = strategy
            strategy_first[target] = group.strategy_first[index]
          end
        end
        new(dc:, quant_dc:, strategies:, strategy_first:, quant_field:, sharpness:, ytox_map:, ytob_map:,
            used_strategies: groups.flat_map(&:used_strategies).uniq.sort.freeze, x: 0, y: 0)
      end

      def self.smooth!(group, dc_factors)
        width = group.dc.first.width
        height = group.dc.first.height
        return group if width <= 2 || height <= 2

        w1 = 0.20345139757231578
        w2 = 0.0334829185968739
        w0 = 1.0 - (4.0 * (w1 + w2))
        output = group.dc.map do |source|
          Plane.new(width, height).tap { |target| target.data.replace(source.data) }
        end
        1.upto(height - 2) do |y|
          1.upto(width - 2) do |x|
            centres = group.dc.map { _1[x, y] }
            smoothed = group.dc.map do |plane|
              corners = plane[x - 1, y - 1] + plane[x + 1, y - 1] +
                        plane[x - 1, y + 1] + plane[x + 1, y + 1]
              sides = plane[x - 1, y] + plane[x + 1, y] + plane[x, y - 1] + plane[x, y + 1]
              (w2 * corners) + (w1 * sides) + (w0 * plane[x, y])
            end
            gap = 3.times.reduce(0.5) do |value, channel|
              [value, ((centres[channel] - smoothed[channel]) /
                                                             dc_factors[channel]).abs].max
            end
            factor = [0.0, 3.0 - (4.0 * gap)].max
            3.times do |channel|
              output[channel][x, y] = centres[channel] +
                                      ((smoothed[channel] - centres[channel]) * factor)
            end
          end
        end
        group.dc.each_index { |channel| group.dc[channel].data.replace(output[channel].data) }
        group
      end

      def self.blit_plane!(source, target, x, y)
        source.height.times do |row|
          target.data[((y + row) * target.width) + x, source.width] = source.data[row * source.width, source.width]
        end
      end
      private_class_method :blit_plane!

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
