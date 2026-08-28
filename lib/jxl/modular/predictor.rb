# frozen_string_literal: true

module JXL
  module Modular
    module Predictor
      module_function

      def properties(plane, x, y, channel:, group: 0, previous_gradient: 0, weighted_property: 0, references: [])
        neighbors = neighbors(plane, x, y)
        left = neighbors[:left]
        top = neighbors[:top]
        topleft = neighbors[:topleft]
        values = [channel, group, y, x, top.abs, left.abs, top, left,
                  left - previous_gradient, left + top - topleft,
                  left - topleft, topleft - top, top - neighbors[:topright],
                  top - neighbors[:toptop], left - neighbors[:leftleft], weighted_property]
        references.reverse_each do |reference|
          next unless reference.width == plane.width && reference.height == plane.height

          value = reference[x, y]
          ref_left = x.positive? ? reference[x - 1, y] : 0
          ref_top = y.positive? ? reference[x, y - 1] : ref_left
          ref_topleft = x.positive? && y.positive? ? reference[x - 1, y - 1] : ref_left
          residual = value - gradient(ref_left, ref_top, ref_topleft)
          values.push(value.abs, value, residual.abs, residual)
        end
        values.map { Num.i32(_1) }
      end

      def predict(kind, plane, x, y)
        n = neighbors(plane, x, y)
        case kind
        when 0 then 0
        when 1 then n[:left]
        when 2 then n[:top]
        when 3 then Num.cdiv(n[:left] + n[:top], 2)
        when 4 then select(n[:left], n[:top], n[:topleft])
        when 5 then gradient(n[:left], n[:top], n[:topleft])
        when 7 then n[:topright]
        when 8 then n[:topleft]
        when 9 then n[:leftleft]
        when 10 then Num.cdiv(n[:left] + n[:topleft], 2)
        when 11 then Num.cdiv(n[:topleft] + n[:top], 2)
        when 12 then Num.cdiv(n[:top] + n[:topright], 2)
        when 13
          Num.cdiv((6 * n[:top]) - (2 * n[:toptop]) + (7 * n[:left]) + n[:leftleft] +
                   n[:toprightright] + (3 * n[:topright]) + 8, 16)
        else
          raise UnsupportedFeatureError, "weighted modular predictor"
        end
      end

      def gradient(left, top, topleft) = (left + top - topleft).clamp([left, top].min, [left, top].max)

      def select(left, top, topleft)
        predicted = left + top - topleft
        (predicted - left).abs < (predicted - top).abs ? left : top
      end

      def neighbors(plane, x, y)
        left =
          if x.positive?
            plane[x - 1, y]
          elsif y.positive?
            plane[x, y - 1]
          else
            0
          end
        top = y.positive? ? plane[x, y - 1] : left
        topright = y.positive? && x + 1 < plane.width ? plane[x + 1, y - 1] : top
        {
          left:, top:,
          topleft: x.positive? && y.positive? ? plane[x - 1, y - 1] : left,
          topright:,
          leftleft: x > 1 ? plane[x - 2, y] : left,
          toptop: y > 1 ? plane[x, y - 2] : top,
          toprightright: y.positive? && x + 2 < plane.width ? plane[x + 2, y - 1] : topright
        }
      end
    end
  end
end
