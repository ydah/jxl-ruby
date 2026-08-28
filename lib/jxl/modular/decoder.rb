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
        unless parsed.sections.one? && frame.passes.count == 1 # rubocop:disable Style/CollectionQuerying
          raise UnsupportedFeatureError, "multi-group modular frame decoding"
        end

        metadata = parsed.basic_info.metadata
        reader = Bit::Reader.new(parsed.sections.first)
        read_dc_quantization(reader)
        raise UnsupportedFeatureError, "frame without a global MA tree" unless Bit::Field.read_bool(reader)

        tree = MATree.read(reader, max_nodes: [1024 + (frame.width * frame.height / 4), 1 << 22].min)
        entropy = Entropy::Decoder.read(reader, tree.leaf_count, defer_state: true)
        header = GroupHeader.read(reader)
        raise CorruptError, "missing global MA tree" unless header.use_global_tree

        entropy.start(distance_multiplier: frame.width)
        channels = Array.new(colour_channels(metadata, frame) + metadata.extra_channels.length) do |channel|
          decode_channel(reader, entropy, tree, frame.width, frame.height, channel)
        end
        entropy.final_state!
        header.transforms.reverse_each { |transform| inverse_rct!(channels, transform) }
        Image.new(width: frame.width, height: frame.height, channels:, metadata:)
      end

      def decode_channel(_reader, entropy, tree, width, height, channel)
        plane = Plane.new(width, height)
        height.times do |y|
          previous_gradient = 0
          width.times do |x|
            properties = Predictor.properties(plane, x, y, channel:, previous_gradient:)
            previous_gradient = properties[9]
            leaf = tree.leaf(properties)
            residual = Num.unpack_signed(entropy.read_uint(leaf.context))
            guess = Predictor.predict(leaf.predictor, plane, x, y) + leaf.offset
            plane[x, y] = (residual * leaf.multiplier) + guess
          end
        end
        plane
      end
      private_class_method :decode_channel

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
