#!/usr/bin/env ruby
# frozen_string_literal: true

cases = %w[
  alpha_nonpremultiplied alpha_premultiplied alpha_triangles animation_icos4d
  animation_newtons_cradle animation_spline bench_oriented_brg bicycles bike
  blendmodes cafe cmyk_layers delta_palette grayscale grayscale_jpeg
  grayscale_public_university lossless_pfm lz77_flower noise opsin_inverse
  patches patches_lossless progressive spot sunset_logo upsampling
]

puts "test case                     | status"
puts "------------------------------+----------------"
cases.each { |name| puts format("%-30s| pending", name) }
puts format("%<name>-30s| 0/%<total>d", name: "", total: cases.length)
