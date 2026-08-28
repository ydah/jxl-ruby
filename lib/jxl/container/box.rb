# frozen_string_literal: true

module JXL
  module Container
    Box = Data.define(:type, :payload, :size, :offset, :uuid)
  end
end
