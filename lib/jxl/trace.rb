# frozen_string_literal: true

module JXL
  module Trace
    module_function

    def br(bits, value, position) = write("BR n=#{bits} val=#{value} pos=#{position}")
    def field(name, value) = write("FIELD name=#{name} val=#{value}")
    def symbol(context, value) = write("SYM ctx=#{context} val=#{value}")

    def write(line)
      return unless (path = ENV.fetch("JXL_TRACE_FILE", nil))

      (@file ||= File.open(path, "w")).puts(line)
      @file.flush
    end

    def close
      @file&.close
      @file = nil
    end
  end
end

at_exit { JXL::Trace.close }
