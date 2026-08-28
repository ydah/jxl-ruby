# frozen_string_literal: true

module JXL
  module Modular
    MANode = Data.define(:property, :split_value, :left, :right, :predictor, :offset, :multiplier, :context) do
      def leaf? = property == -1
    end

    class MATree
      attr_reader :nodes, :leaf_count

      def initialize(nodes, leaf_count)
        @nodes = nodes
        @leaf_count = leaf_count
      end

      def self.read(reader, max_nodes: 1 << 20)
        decoder = Entropy::Decoder.read(reader, 6)
        nodes = []
        leaves = 0
        pending = 1
        while pending.positive?
          raise ResourceLimitError, "MA tree is too large" if nodes.length >= max_nodes

          pending -= 1
          property = decoder.read_uint(1) - 1
          raise CorruptError, "invalid MA tree property" unless property.between?(-1, 255)

          if property == -1
            nodes << read_leaf(decoder, leaves)
            leaves += 1
          else
            split = Num.unpack_signed(decoder.read_uint(0))
            left = nodes.length + pending + 1
            nodes << MANode.new(property:, split_value: split, left:, right: left + 1,
                                predictor: nil, offset: nil, multiplier: nil, context: nil)
            pending += 2
          end
        end
        decoder.final_state!
        validate!(nodes)
        new(nodes, leaves)
      end

      def leaf(properties)
        index = 0
        loop do
          node = nodes.fetch(index)
          return node if node.leaf?

          index = (properties[node.property] || 0) > node.split_value ? node.left : node.right
        end
      end

      def inspect_tree
        nodes.each_with_index.map do |node, index|
          if node.leaf?
            "#{index}: leaf ctx=#{node.context} pred=#{node.predictor} offset=#{node.offset} mul=#{node.multiplier}"
          else
            "#{index}: p#{node.property}>#{node.split_value} ? #{node.left} : #{node.right}"
          end
        end.join("\n")
      end

      def weighted? = nodes.any? { _1.property == 15 || _1.predictor == 6 }

      def self.read_leaf(decoder, context)
        predictor = decoder.read_uint(2)
        raise CorruptError, "invalid modular predictor" unless predictor.between?(0, 13)

        offset = Num.unpack_signed(decoder.read_uint(3))
        multiplier_log = decoder.read_uint(4)
        raise CorruptError, "invalid modular multiplier" if multiplier_log >= 31

        multiplier_bits = decoder.read_uint(5)
        raise CorruptError, "invalid modular multiplier" if multiplier_bits >= (1 << (31 - multiplier_log)) - 1

        MANode.new(property: -1, split_value: nil, left: nil, right: nil, predictor:, offset:,
                   multiplier: (multiplier_bits + 1) << multiplier_log, context:)
      end
      private_class_method :read_leaf

      def self.validate!(nodes)
        nodes.each do |node|
          next if node.leaf?

          unless node.left.between?(0, nodes.length - 1) && node.right.between?(0, nodes.length - 1)
            raise CorruptError, "invalid MA tree child"
          end
        end
      end
      private_class_method :validate!
    end
  end
end
