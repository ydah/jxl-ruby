# frozen_string_literal: true

module JXL
  module Color
    module Transfer
      module_function

      def from_linear!(channels, function, gamma: nil)
        channels.first(3).each { |plane| plane.data.map! { encode(_1, function, gamma:) } }
        channels
      end

      def encode(value, function, gamma: nil)
        return value if function == 8
        return value**(1.0 / gamma) if function == 65_535 && gamma
        raise UnsupportedFeatureError, "transfer function #{function}" unless function == 13

        sign = value.negative? ? -1.0 : 1.0
        magnitude = value.abs
        sign * (magnitude <= 0.0031308 ? 12.92 * magnitude : (1.055 * (magnitude**(1.0 / 2.4))) - 0.055)
      end
    end
  end
end
