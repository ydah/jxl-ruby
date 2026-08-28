#!/usr/bin/env ruby
# frozen_string_literal: true

unless ARGV.length == 2
  warn "usage: #{$PROGRAM_NAME} REFERENCE ACTUAL"
  exit 2
end

reference_path, actual_path = ARGV
reference = File.foreach(reference_path)
actual = File.foreach(actual_path)
context = []
line_number = 0

loop do
  expected = begin
    reference.next
  rescue StopIteration
    nil
  end
  received = begin
    actual.next
  rescue StopIteration
    nil
  end
  break if expected.nil? && received.nil?

  line_number += 1
  if expected != received
    warn "mismatch at line #{line_number}"
    warn "reference: #{expected&.chomp || '<end of file>'}"
    warn "actual:    #{received&.chomp || '<end of file>'}"
    warn "previous #{context.length} lines:"
    context.each { |line| warn "  #{line.chomp}" }
    exit 1
  end

  context << expected
  context.shift if context.length > 20
end

puts "matched #{line_number} lines"
