# frozen_string_literal: true

RSpec.describe JXL::BasicInfo do
  cases = {
    "alpha_triangles" => [1024, 1024, 9, 1, 0, false],
    "grayscale" => [200, 200, 8, 0, 1, false],
    "animation_icos4d" => [128, 128, 8, 1, 0, true],
    "lossless_pfm" => [500, 500, 32, 0, 0, false]
  }.freeze

  cases.each do |name, expected|
    it "parses #{name} basic metadata" do
      path = "/private/tmp/jxl-conformance/testcases/#{name}/input.jxl"
      skip "conformance checkout unavailable" unless File.exist?(path)

      info = described_class.read(File.binread(path), max_pixels: 1_000_000_000)
      metadata = info.metadata
      actual = [info.width, info.height, metadata.bit_depth.bits_per_sample,
                metadata.extra_channels.length, metadata.colour_encoding.colour_space, !metadata.animation.nil?]
      expect(actual).to eq(expected)
    end
  end
end
