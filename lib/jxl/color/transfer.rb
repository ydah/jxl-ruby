# frozen_string_literal: true

module JXL
  module Color
    module Transfer
      module_function

      def from_linear!(channels, function, gamma: nil, intensity_target: 255.0)
        channels.first(3).each do |plane|
          plane.data.map! { encode(_1, function, gamma:, intensity_target:) }
        end
        channels
      end

      def encode(value, function, gamma: nil, intensity_target: 255.0)
        return value if function == 8
        return value.positive? ? value**(gamma / 10_000_000.0) : 0.0 if function.nil? && gamma
        return value.positive? ? value**(1.0 / 2.6) : 0.0 if function == 17
        return bt709(value) if function == 1
        return pq(value, intensity_target) if function == 16
        return hlg(value) if function == 18
        raise UnsupportedFeatureError, "transfer function #{function}" unless function == 13

        sign = value.negative? ? -1.0 : 1.0
        magnitude = value.abs
        sign * (magnitude <= 0.0031308 ? 12.92 * magnitude : (1.055 * (magnitude**(1.0 / 2.4))) - 0.055)
      end

      def to_linear!(channels, function, gamma: nil, intensity_target: 255.0)
        channels.first(3).each do |plane|
          plane.data.map! { decode(_1, function, gamma:, intensity_target:) }
        end
        channels
      end

      def decode(value, function, gamma: nil, intensity_target: 255.0)
        return value if function == 8
        return signed_power(value, 10_000_000.0 / gamma) if function.nil? && gamma
        return signed_power(value, 2.6) if function == 17
        return value < 0.081 ? value / 4.5 : ((value + 0.099) / 1.099)**(1.0 / 0.45) if function == 1
        return inverse_pq(value, intensity_target) if function == 16
        return inverse_hlg(value) if function == 18
        raise UnsupportedFeatureError, "transfer function #{function}" unless function == 13

        sign = value.negative? ? -1.0 : 1.0
        magnitude = value.abs
        sign * (magnitude <= 0.04045 ? magnitude / 12.92 : ((magnitude + 0.055) / 1.055)**2.4)
      end

      def bt709(value)
        value < 0.018 ? 4.5 * value : (1.099 * (value**0.45)) - 0.099
      end
      private_class_method :bt709

      def pq(value, intensity_target)
        return 0.0 if value.zero?

        sign = value.negative? ? -1.0 : 1.0
        m1 = 2610.0 / 16_384
        m2 = (2523.0 / 4096) * 128
        scaled = (value.abs * intensity_target / 10_000.0)**m1
        sign * ((((3424.0 / 4096) + (scaled * (2413.0 / 4096) * 32)) /
                 (1.0 + (scaled * (2392.0 / 4096) * 32)))**m2)
      end
      private_class_method :pq

      def hlg(value)
        return 0.0 if value.zero?

        sign = value.negative? ? -1.0 : 1.0
        magnitude = value.abs
        encoded = if magnitude <= 1.0 / 12
                    Math.sqrt(3.0 * magnitude)
                  else
                    (0.17883277 * Math.log((12 * magnitude) - (1 - (4 * 0.17883277)))) + 0.5599107295
                  end
        sign * encoded
      end
      private_class_method :hlg

      def inverse_pq(value, intensity_target)
        sign = value.negative? ? -1.0 : 1.0
        m1 = 2610.0 / 16_384
        m2 = (2523.0 / 4096) * 128
        encoded = value.abs**(1.0 / m2)
        numerator = [encoded - (3424.0 / 4096), 0.0].max
        denominator = ((2413.0 / 4096) * 32) - (encoded * (2392.0 / 4096) * 32)
        sign * ((numerator / denominator)**(1.0 / m1)) * 10_000.0 / intensity_target
      end
      private_class_method :inverse_pq

      def inverse_hlg(value)
        sign = value.negative? ? -1.0 : 1.0
        magnitude = value.abs
        linear = if magnitude <= 0.5
                   magnitude * magnitude / 3.0
                 else
                   (Math.exp((magnitude - 0.5599107295) / 0.17883277) + (1 - (4 * 0.17883277))) / 12.0
                 end
        sign * linear
      end
      private_class_method :inverse_hlg

      def signed_power(value, exponent) = (value.negative? ? -1.0 : 1.0) * (value.abs**exponent)
      private_class_method :signed_power
    end
  end
end
