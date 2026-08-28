# frozen_string_literal: true

module JXL
  module Modular
    module Predictor
      module_function

      def properties(plane, x, y, channel:, group: 0, previous_gradient: 0, weighted_property: 0, references: [])
        data = plane.data
        width = plane.width
        index = (y * width) + x
        left = if x.positive?
                 data[index - 1]
               elsif y.positive?
                 data[index - width]
               else
                 0
               end
        top = y.positive? ? data[index - width] : left
        topleft = x.positive? && y.positive? ? data[index - width - 1] : left
        topright = y.positive? && x + 1 < width ? data[index - width + 1] : top
        leftleft = x > 1 ? data[index - 2] : left
        toptop = y > 1 ? data[index - (2 * width)] : top
        values = [channel, group, y, x, top.abs, left.abs, top, left,
                  left - previous_gradient, left + top - topleft,
                  left - topleft, topleft - top, top - topright,
                  top - toptop, left - leftleft, weighted_property]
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
        data = plane.data
        width = plane.width
        index = (y * width) + x
        left = if x.positive?
                 data[index - 1]
               elsif y.positive?
                 data[index - width]
               else
                 0
               end
        top = y.positive? ? data[index - width] : left
        topleft = x.positive? && y.positive? ? data[index - width - 1] : left
        topright = y.positive? && x + 1 < width ? data[index - width + 1] : top
        case kind
        when 0 then 0
        when 1 then left
        when 2 then top
        when 3 then Num.cdiv(left + top, 2)
        when 4 then select(left, top, topleft)
        when 5 then gradient(left, top, topleft)
        when 7 then topright
        when 8 then topleft
        when 9 then x > 1 ? data[index - 2] : left
        when 10 then Num.cdiv(left + topleft, 2)
        when 11 then Num.cdiv(topleft + top, 2)
        when 12 then Num.cdiv(top + topright, 2)
        when 13
          toptop = y > 1 ? data[index - (2 * width)] : top
          leftleft = x > 1 ? data[index - 2] : left
          toprightright = y.positive? && x + 2 < width ? data[index - width + 2] : topright
          Num.cdiv((6 * top) - (2 * toptop) + (7 * left) + leftleft + toprightright + (3 * topright) + 8, 16)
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
