# frozen_string_literal: true

module JXL
  module VarDCT
    module CoeffOrder
      ORDER_REPRESENTATIVES = [0, 1, 4, 5, 6, 8, 10, 18, 19, 21, 22, 24, 25].freeze

      module_function

      def read(reader, used_orders, used_strategies)
        decoder = Entropy::Decoder.read(reader, 8) unless used_orders.zero?
        used_order_ids = used_strategies.map { AcStrategy[_1].order }.uniq
        result = {}
        ORDER_REPRESENTATIVES.each_with_index do |strategy_id, order|
          next if !used_order_ids.include?(order) && used_orders[order].zero?

          strategy = AcStrategy[strategy_id]
          natural = strategy.natural_order
          3.times do |channel|
            permutation = if used_orders[order].zero?
                            natural
                          else
                            Entropy::Permutation.read_with_decoder(
                              decoder, natural.length, skip: strategy.blocks_x * strategy.blocks_y
                            ).map { natural[_1] }
                          end
            result[[order, channel]] = permutation if used_order_ids.include?(order)
          end
        end
        decoder&.final_state!
        result
      end
    end
  end
end
