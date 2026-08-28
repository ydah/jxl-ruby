# frozen_string_literal: true

module JXL
  module VarDCT
    COEFFICIENT_FREQUENCY_CONTEXT = [
      0xBAD, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14,
      15, 15, 16, 16, 17, 17, 18, 18, 19, 19, 20, 20, 21, 21, 22, 22,
      23, 23, 23, 23, 24, 24, 24, 24, 25, 25, 25, 25, 26, 26, 26, 26,
      27, 27, 27, 27, 28, 28, 28, 28, 29, 29, 29, 29, 30, 30, 30, 30
    ].freeze
    COEFFICIENT_NONZERO_CONTEXT = [
      0xBAD, 0, 31, 62, 62, 93, 93, 93, 93, 123, 123, 123, 123,
      152, 152, 152, 152, 152, 152, 152, 152, 180, 180, 180, 180, 180,
      180, 180, 180, 180, 180, 180, 180, 206, 206, 206, 206, 206, 206,
      206, 206, 206, 206, 206, 206, 206, 206, 206, 206, 206, 206, 206,
      206, 206, 206, 206, 206, 206, 206, 206, 206, 206, 206, 206, 206
    ].freeze
    QuantizedBlock = Data.define(:x, :y, :strategy, :coefficients)
    PassGroup = Data.define(:blocks) do
      def self.merge(groups)
        return groups.first if groups.one?

        blocks = groups.first.blocks.each_index.map do |index|
          pass_blocks = groups.map { _1.blocks.fetch(index) }
          first = pass_blocks.first
          unless pass_blocks.all? { _1.x == first.x && _1.y == first.y && _1.strategy == first.strategy }
            raise CorruptError, "progressive AC blocks differ between passes"
          end

          coefficients = 3.times.map do |channel|
            first.coefficients[channel].each_index.map do |coefficient|
              pass_blocks.sum { _1.coefficients[channel][coefficient] }
            end
          end
          QuantizedBlock.new(x: first.x, y: first.y, strategy: first.strategy, coefficients:)
        end
        new(blocks:)
      end

      def self.read(reader, frame, lf_global, lf_group, hf_global, pass_index: 0, group_index: 0)
        pass = hf_global.passes.fetch(pass_index)
        selector_bits = (hf_global.histogram_count - 1).bit_length
        selector = selector_bits.zero? ? 0 : reader.read(selector_bits)
        raise CorruptError, "invalid AC histogram selector" if selector >= hf_global.histogram_count

        context_offset = selector * lf_global.block_context_map.ac_context_count
        decoder = pass.entropy.fork(reader, distance_multiplier: 0)
        blocks = decode_blocks(decoder, frame, lf_global.block_context_map, lf_group,
                               pass.orders, context_offset, frame.passes.shifts.fetch(pass_index), group_index)
        decoder.final_state!
        if lf_global.modular_group
          group_dim = 128 << frame.group_size_shift
          groups_x = Num.ceil_div(frame.encoded_width, group_dim)
          dc_groups = Num.ceil_div(frame.blocks_width, group_dim) * Num.ceil_div(frame.blocks_height, group_dim)
          group_count = groups_x * Num.ceil_div(frame.encoded_height, group_dim)
          stream_id = 1 + (3 * dc_groups) + 17 + (group_count * pass_index) + group_index
          Modular::Decoder.decode_grouped_pass!(reader, lf_global.modular_group, frame.passes,
                                                pass_index:, group_index:, groups_x:, stream_id:)
        end
        new(blocks:)
      end

      def self.decode_blocks(decoder, frame, context_map, lf_group, orders, context_offset, shift, group_index)
        frame_width = frame.blocks_width
        frame_height = frame.blocks_height
        group_dim = 128 << frame.group_size_shift
        groups_x = Num.ceil_div(frame.encoded_width, group_dim)
        block_group_dim = group_dim / 8
        x0 = (group_index % groups_x) * block_group_dim
        y0 = (group_index / groups_x) * block_group_dim
        width = [block_group_dim, frame_width - x0].min
        height = [block_group_dim, frame_height - y0].min
        nonzeros = frame.chroma_subsampling.map do |hshift, vshift|
          Plane.new(width >> hshift, height >> vshift)
        end
        blocks = []
        height.times do |y|
          width.times do |x|
            absolute_x = x0 + x
            absolute_y = y0 + y
            next unless lf_group.strategy_first[(absolute_y * frame_width) + absolute_x]

            strategy = lf_group.strategies[(absolute_y * frame_width) + absolute_x]
            coefficients = Array.new(3) { Array.new(strategy.coefficient_count, 0) }
            [1, 0, 2].each do |channel|
              hshift, vshift = frame.chroma_subsampling[channel]
              next unless absolute_x.nobits?((1 << hshift) - 1) && absolute_y.nobits?((1 << vshift) - 1)

              decode_channel!(decoder, context_map, lf_group, nonzeros[channel], coefficients[channel],
                              orders.fetch([strategy.order, channel]), strategy, channel, x >> hshift, y >> vshift,
                              absolute_x, absolute_y, context_offset, shift)
            end
            blocks << QuantizedBlock.new(x: absolute_x, y: absolute_y, strategy:, coefficients:)
          end
        end
        blocks
      end
      private_class_method :decode_blocks

      def self.decode_channel!(decoder, map, lf_group, nonzeros, coefficients, order,
                               strategy, channel, x, y, absolute_x, absolute_y, context_offset, shift)
        predicted = predict_nonzeros(nonzeros, x, y)
        block_context = map.context(lf_group.quant_dc[absolute_x, absolute_y],
                                    lf_group.quant_field[absolute_x, absolute_y], strategy.order, channel)
        count = decoder.read_uint(context_offset + map.nonzero_context(predicted, block_context))
        covered = strategy.blocks_x * strategy.blocks_y
        raise CorruptError, "too many nonzero AC coefficients" if count > strategy.coefficient_count - covered

        average = (count + covered - 1) >> strategy.log2_blocks
        strategy.blocks_y.times do |dy|
          strategy.blocks_x.times { |dx| nonzeros[x + dx, y + dy] = average }
        end
        decode_coefficients!(decoder, map, coefficients, order, covered, strategy.log2_blocks,
                             block_context, context_offset, count, shift)
      end
      private_class_method :decode_channel!

      def self.decode_coefficients!(decoder, map, coefficients, order, covered, log2_blocks,
                                    block_context, context_offset, count, shift)
        previous = count > coefficients.length / 16 ? 0 : 1
        k = covered
        while k < coefficients.length && count.positive?
          context = coefficient_context(count, k, covered, log2_blocks, previous)
          packed = decoder.read_uint(context_offset + map.coefficient_context_offset(block_context) + context)
          coefficients[order[k]] += Num.unpack_signed(packed) << shift
          previous = packed.zero? ? 0 : 1
          count -= previous
          k += 1
        end
        raise CorruptError, "nonzero AC coefficients exceed scan" unless count.zero?
      end
      private_class_method :decode_coefficients!

      def self.predict_nonzeros(plane, x, y)
        return 32 if x.zero? && y.zero?
        return plane[x, y - 1] if x.zero?
        return plane[x - 1, y] if y.zero?

        (plane[x, y - 1] + plane[x - 1, y] + 1) / 2
      end
      private_class_method :predict_nonzeros

      def self.coefficient_context(nonzeros, k, covered, log2_blocks, previous)
        nonzeros = (nonzeros + covered - 1) >> log2_blocks
        k >>= log2_blocks
        raise CorruptError, "invalid AC coefficient context" unless nonzeros.between?(1, 63) && k.between?(1, 63)

        ((COEFFICIENT_NONZERO_CONTEXT[nonzeros] + COEFFICIENT_FREQUENCY_CONTEXT[k]) * 2) + previous
      end
      private_class_method :coefficient_context
    end
  end
end
