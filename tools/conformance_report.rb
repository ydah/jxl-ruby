#!/usr/bin/env ruby
# frozen_string_literal: true

require "json"

path = ENV.fetch("JXL_CONFORMANCE_RESULTS") do
  abort "set JXL_CONFORMANCE_RESULTS to the official conformance runner JSON"
end
results = JSON.parse(File.read(path))

puts "test case                     | status | max RMSE  | peak"
puts "------------------------------+--------+-----------+-----------"
results.each do |result|
  comparisons = result.filter_map { |key, value| value if key.match?(/\Aframe\d+_compare_npy\z/) }
  rms = comparisons.filter_map { _1["actual_rmse"] }.max
  peak = comparisons.filter_map { _1["actual_peak_error"] }.max
  values = { name: result.fetch("test_id"), status: result["success"] ? "pass" : "FAIL",
             rms: rms ? format("%.3g", rms) : "-", peak: peak ? format("%.3g", peak) : "-" }
  puts format("%<name>-30s| %<status>-7s| %<rms>9s | %<peak>9s", **values)
end
passed = results.count { _1["success"] }
puts format("%<name>-30s| %<passed>d/%<total>d", name: "", passed:, total: results.length)
exit 1 unless passed == results.length
