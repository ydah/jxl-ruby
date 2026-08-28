# frozen_string_literal: true

module JXL
  module Container
    module Signature
      CODESTREAM = "\xFF\x0A".b
      CONTAINER = "\x00\x00\x00\x0CJXL \r\n\x87\n".b

      module_function

      def detect(data)
        return :codestream if data.start_with?(CODESTREAM)
        return :container if data.start_with?(CONTAINER)

        :unknown
      end
    end
  end
end
