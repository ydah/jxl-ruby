# frozen_string_literal: true

module JXL
  class Error < StandardError; end
  class FormatError < Error; end
  class SignatureError < FormatError; end
  class TruncatedError < FormatError; end
  class CorruptError < FormatError; end
  class UnsupportedFeatureError < Error; end
  class ResourceLimitError < Error; end
  class InternalError < Error; end
end
