# frozen_string_literal: true

module JXL
  Image = Data.define(:width, :height, :channels, :metadata)

  module Modular
    module Decoder
      module_function

      def decode(data, max_pixels: 100_000_000)
        parsed = Codestream::Reader.new(data, max_pixels:).read_headers
        frame = parsed.frame_header
        raise UnsupportedFeatureError, "VarDCT frame decoding" unless frame.encoding == :modular
        raise UnsupportedFeatureError, "multi-pass modular frame decoding" unless frame.passes.count == 1 # rubocop:disable Style/CollectionQuerying

        metadata = parsed.basic_info.metadata
        return decode_grouped(parsed, metadata) unless parsed.sections.one?

        reader = Bit::Reader.new(parsed.sections.first)
        read_dc_quantization(reader)
        raise UnsupportedFeatureError, "frame without a global MA tree" unless Bit::Field.read_bool(reader)

        tree = MATree.read(reader, max_nodes: [1024 + (frame.width * frame.height / 4), 1 << 22].min)
        entropy = Entropy::Decoder.read(reader, tree.leaf_count, defer_state: true)
        header = GroupHeader.read(reader)
        raise CorruptError, "missing global MA tree" unless header.use_global_tree

        entropy.start(distance_multiplier: frame.width)
        channels = Array.new(colour_channels(metadata, frame) + metadata.extra_channels.length) do |channel|
          decode_channel(entropy, tree, header.weighted, frame.width, frame.height, channel)
        end
        entropy.final_state!
        header.transforms.reverse_each { |transform| inverse_rct!(channels, transform) }
        Image.new(width: frame.width, height: frame.height, channels:, metadata:)
      end

      def decode_grouped(parsed, metadata)
        frame = parsed.frame_header
        group_dim = 128 << frame.group_size_shift
        groups_x = Num.ceil_div(frame.width, group_dim)
        groups_y = Num.ceil_div(frame.height, group_dim)
        dc_groups = Num.ceil_div(Num.ceil_div(frame.width, 8), group_dim) *
                    Num.ceil_div(Num.ceil_div(frame.height, 8), group_dim)

        global_reader = Bit::Reader.new(parsed.sections.first)
        read_dc_quantization(global_reader)
        raise UnsupportedFeatureError, "frame without a global MA tree" unless Bit::Field.read_bool(global_reader)

        tree = MATree.read(global_reader, max_nodes: [1024 + (frame.width * frame.height / 4), 1 << 22].min)
        entropy = Entropy::Decoder.read(global_reader, tree.leaf_count, defer_state: true)
        global_header = GroupHeader.read(global_reader)
        raise CorruptError, "missing global MA tree" unless global_header.use_global_tree

        count = colour_channels(metadata, frame) + metadata.extra_channels.length
        channels = Array.new(count) { Plane.new(frame.width, frame.height) }
        group_start = 2 + dc_groups
        (groups_x * groups_y).times do |group|
          x = (group % groups_x) * group_dim
          y = (group / groups_x) * group_dim
          width = [group_dim, frame.width - x].min
          height = [group_dim, frame.height - y].min
          reader = Bit::Reader.new(parsed.sections.fetch(group_start + group))
          header = GroupHeader.read(reader)
          raise CorruptError, "missing global MA tree" unless header.use_global_tree

          stream_id = 1 + (3 * dc_groups) + 17 + group
          group_entropy = entropy.fork(reader, distance_multiplier: width)
          decoded = Array.new(count) do |channel|
            decode_channel(group_entropy, tree, header.weighted, width, height, channel, stream_id)
          end
          group_entropy.final_state!
          header.transforms.reverse_each { |transform| inverse_rct!(decoded, transform) }
          decoded.each_with_index { |plane, channel| blit!(plane, channels[channel], x, y) }
        end
        global_header.transforms.reverse_each { |transform| inverse_rct!(channels, transform) }
        Image.new(width: frame.width, height: frame.height, channels:, metadata:)
      end
      private_class_method :decode_grouped

      def decode_channel(entropy, tree, weighted_header, width, height, channel, group = 0)
        plane = Plane.new(width, height)
        weighted = Weighted.new(weighted_header, width) if tree.weighted?
        height.times do |y|
          previous_gradient = 0
          width.times do |x|
            weighted_guess = weighted&.predict(plane, x, y)
            properties = Predictor.properties(plane, x, y,
                                              channel:, group:, previous_gradient:,
                                              weighted_property: weighted&.property || 0)
            previous_gradient = properties[9]
            leaf = tree.leaf(properties)
            residual = Num.unpack_signed(entropy.read_uint(leaf.context))
            prediction = leaf.predictor == 6 ? weighted_guess : Predictor.predict(leaf.predictor, plane, x, y)
            guess = prediction + leaf.offset
            plane[x, y] = (residual * leaf.multiplier) + guess
            weighted&.update(plane[x, y], x)
          end
        end
        plane
      end
      private_class_method :decode_channel

      def blit!(source, target, x, y)
        source.height.times do |row|
          target.data[((y + row) * target.width) + x, source.width] =
            source.data[row * source.width, source.width]
        end
      end
      private_class_method :blit!

      def colour_channels(metadata, frame)
        grayscale = metadata.colour_encoding.colour_space == 1
        grayscale && frame.colour_transform == :none ? 1 : 3
      end
      private_class_method :colour_channels

      def read_dc_quantization(reader)
        return if Bit::Field.read_bool(reader)

        3.times do
          value = Bit::Field.f16(reader) / 128.0
          raise CorruptError, "invalid DC quantization" unless value.positive?
        end
      end
      private_class_method :read_dc_quantization

      def inverse_rct!(channels, transform)
        first = transform.begin_channel
        raise CorruptError, "RCT channel range" if first + 2 >= channels.length

        type = transform.rct_type % 7
        permutation = transform.rct_type / 7
        return permute!(channels, first, permutation) if type.zero?

        targets = [permutation % 3, (permutation + 1 + (permutation / 3)) % 3,
                   (permutation + 2 - (permutation / 3)) % 3]
        source = channels.slice(first, 3)
        source.first.data.length.times do |index|
          a, b, c = source.map { |plane| plane.data[index] }
          if type == 6
            tmp = a - (c >> 1)
            blue = tmp - (b >> 1)
            values = [blue + b, tmp + c, blue]
          else
            c += a if type.odd?
            second = type >> 1
            b += a if second == 1
            b += (a + c) >> 1 if second == 2
            values = [a, b, c]
          end
          targets.each_with_index { |target, i| channels[first + target].data[index] = values[i] }
        end
      end
      private_class_method :inverse_rct!

      def permute!(channels, first, permutation)
        source = channels.slice(first, 3)
        targets = [permutation % 3, (permutation + 1 + (permutation / 3)) % 3,
                   (permutation + 2 - (permutation / 3)) % 3]
        targets.each_with_index { |target, index| channels[first + target] = source[index] }
      end
      private_class_method :permute!
    end
  end
end
