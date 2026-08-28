#!/usr/bin/env ruby
# frozen_string_literal: true

require "timeout"
require_relative "../lib/jxl"

mode = ARGV.fetch(0) { abort "usage: tools/fuzz.rb truncate|bitflip|box" }
root = ENV.fetch("JXL_CORPUS", "/private/tmp/jxl-conformance/testcases")
files = Dir.glob(File.join(root, "**", "input.jxl"))
abort "no JPEG XL inputs under #{root}" if files.empty?
random = Random.new(Integer(ENV.fetch("SEED", "1"), 10))

def exercise(bytes, label)
  Timeout.timeout(Integer(ENV.fetch("FUZZ_TIMEOUT", "30"), 10)) { JXL.decode(bytes, strict: false) }
rescue JXL::Error
  nil
rescue StandardError => e
  warn "#{label}: #{e.class}: #{e.message}"
  raise
end

files.each do |path|
  source = File.binread(path)
  case mode
  when "truncate"
    200.times { |index| exercise(source.byteslice(0, source.bytesize * index / 200), "#{path}:#{index}") }
  when "bitflip"
    Integer(ENV.fetch("FUZZ_ITERATIONS", "10000"), 10).times do |index|
      bytes = source.dup
      position = random.rand(bytes.bytesize)
      bytes.setbyte(position, bytes.getbyte(position) ^ (1 << random.rand(8)))
      exercise(bytes, "#{path}:#{index}")
    end
  when "box"
    next unless JXL::Container::Signature.detect(source) == :container

    [0, 1, 7, 8, 0xFFFF_FFFF].each do |size|
      bytes = source.dup
      bytes[0, 4] = [size].pack("N")
      exercise(bytes, "#{path}:box-size-#{size}")
    end
  else abort "unknown fuzz mode: #{mode}"
  end
end
puts "#{mode}: #{files.length} inputs passed"
