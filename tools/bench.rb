#!/usr/bin/env ruby
# frozen_string_literal: true

require_relative "../lib/jxl"

root = ENV.fetch("JXL_CORPUS", "/private/tmp/jxl-conformance/testcases")
names = ENV.fetch("JXL_BENCH_CASES", "alpha_triangles,grayscale,lz77_flower").split(",")
puts "case                         seconds      MP/s"
puts "---------------------------- -------- ---------"
names.each do |name|
  path = File.join(root, name, "input.jxl")
  next unless File.file?(path)

  data = File.binread(path)
  started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  image = JXL.decode(data)
  elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
  rate = image.width * image.height / elapsed / 1_000_000.0
  puts format("%<name>-28s %<elapsed>8.3f %<rate>9.3f", name:, elapsed:, rate:)
end
