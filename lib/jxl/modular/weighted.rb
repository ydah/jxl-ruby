# frozen_string_literal: true

module JXL
  module Modular
    class Weighted
      DIV_LOOKUP = Array.new(64) { |i| (1 << 24) / (i + 1) }.freeze

      attr_reader :property

      def initialize(header, width)
        @header = header
        @width = width
        @stride = width + 2
        @pred_errors = Array.new(4) { Array.new(@stride * 2, 0) }
        @errors = Array.new(@stride * 2, 0)
      end

      def predict(plane, x, y) # rubocop:disable Metrics/AbcSize
        n = Predictor.neighbors(plane, x, y)
        positions(x, y)
        weights = @pred_errors.each_with_index.map do |errors, i|
          sum = Num.u32(errors[@pos_n] + errors[@pos_ne] + errors[@pos_nw])
          error_weight(sum, @header.weights[i])
        end

        north, west, northeast, northwest, northnorth =
          %i[top left topright topleft toptop].map { n.fetch(_1) << 3 }
        error_west = x.zero? ? 0 : @errors[@current_row + x - 1]
        error_north = @errors[@pos_n]
        error_northwest = @errors[@pos_nw]
        error_northeast = @errors[@pos_ne]
        @property = [error_west, error_north, error_northwest, error_northeast].max_by(&:abs)

        sum = error_north + error_west
        p = @header.p
        @predictions = [
          west + northeast - north,
          north - (((sum + error_northeast) * p[0]) >> 5),
          west - (((sum + error_northwest) * p[1]) >> 5),
          north - (((error_northwest * p[2]) + (error_north * p[3]) + (error_northeast * p[4]) +
                    ((northnorth - north) * p[5]) + ((northwest - west) * p[6])) >> 5)
        ]
        @prediction = weighted_average(weights)
        same_sign = ((error_north ^ error_west) | (error_north ^ error_northwest)).positive?
        return (@prediction + 3) >> 3 if same_sign

        @prediction = @prediction.clamp([west, northeast, north].min, [west, northeast, north].max)
        (@prediction + 3) >> 3
      end

      def update(value, x)
        scaled = value << 3
        @errors[@current_row + x] = Num.i32(@prediction - scaled)
        @pred_errors.each_with_index do |errors, i|
          error = Num.u32(((@predictions[i] - scaled).abs + 3) >> 3)
          errors[@current_row + x] = error
          errors[@previous_row + x + 1] = Num.u32(errors[@previous_row + x + 1] + error)
        end
      end

      private

      def positions(x, y)
        @current_row = y.odd? ? 0 : @stride
        @previous_row = y.odd? ? @stride : 0
        @pos_n = @previous_row + x
        @pos_ne = x < @width - 1 ? @pos_n + 1 : @pos_n
        @pos_nw = x.positive? ? @pos_n - 1 : @pos_n
      end

      def error_weight(error, max_weight)
        shift = [(error + 1).bit_length - 6, 0].max
        4 + ((max_weight * DIV_LOOKUP[error >> shift]) >> shift)
      end

      def weighted_average(weights)
        log_weight = weights.sum.bit_length - 1
        weights.map! { _1 >> (log_weight - 4) }
        sum = weights.sum
        ((weights.each_with_index.sum { |weight, i| @predictions[i] * weight } + (sum >> 1) - 1) *
          DIV_LOOKUP[sum - 1]) >> 24
      end
    end
  end
end
