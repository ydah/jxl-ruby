# frozen_string_literal: true

module JXL
  module Modular
    StreamState = Data.define(:tree, :entropy)
    StreamResult = Data.define(:channels, :header)

    module Stream
      module_function

      def read_global_state(reader, max_nodes: 1 << 20)
        return StreamState.new(tree: nil, entropy: nil) unless Bit::Field.read_bool(reader)

        tree = MATree.read(reader, max_nodes:)
        StreamState.new(tree:, entropy: Entropy::Decoder.read(reader, tree.leaf_count, defer_state: true))
      end

      def decode(reader, shapes, state:, stream_id:, metadata:, max_nodes: 1 << 20)
        return StreamResult.new(channels: [], header: nil) if shapes.empty?

        original_shapes = shapes.map(&:dup)
        header = GroupHeader.read(reader)
        shapes, = TransformOps.encoded_shapes_for(shapes.map(&:dup), header.transforms)
        tree, entropy = code(reader, header, state, shapes, max_nodes)
        decoder = entropy.fork(reader, distance_multiplier: shapes.map(&:first).max)
        channels = Decoder.decode_channels(decoder, tree, header.weighted, shapes, stream_id)
        decoder.final_state!
        Decoder.inverse_transforms!(channels, header, metadata)
        unless channels.map { [_1.width, _1.height] } == original_shapes
          raise CorruptError, "modular transforms changed the requested stream shape"
        end

        StreamResult.new(channels:, header:)
      end

      def code(reader, header, state, shapes, max_nodes)
        if header.use_global_tree
          raise CorruptError, "missing global MA tree" unless state.tree && state.entropy

          return [state.tree, state.entropy]
        end

        limit = [max_nodes, 1024 + shapes.sum { |width, height| width * height }].min
        tree = MATree.read(reader, max_nodes: limit)
        [tree, Entropy::Decoder.read(reader, tree.leaf_count, defer_state: true)]
      end
      private_class_method :code
    end
  end
end
