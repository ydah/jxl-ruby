# frozen_string_literal: true

require "digest"

RSpec.describe JXL::Entropy::ICCStream do
  it "uses the specified ICC entropy contexts" do
    expect(described_class.context(0, 255, 255)).to eq(0)
    expect(described_class.context(128, 255, 255)).to eq(0)
    expect(described_class.context(129, "a".ord, 0)).to eq(17)
    expect(described_class.context(129, 255, 255)).to eq(31)
  end

  it "allows ICC-bearing conformance codestreams to reach their frame headers" do
    path = "/private/tmp/jxl-conformance/testcases/grayscale/input.jxl"
    skip "conformance checkout unavailable" unless File.exist?(path)

    parsed = JXL::Codestream::Reader.new(File.binread(path), max_pixels: 1_000_000_000).read_headers
    expect(parsed.frame_header.width).to be_positive
    expect(parsed.toc.total_size).to be_positive
  end

  it "reconstructs the original ICC profile byte for byte" do
    path = "/private/tmp/jxl-conformance/testcases/spot/input.jxl"
    skip "conformance checkout unavailable" unless File.exist?(path)

    profile = JXL::Codestream::Reader.new(File.binread(path)).read_headers.icc_profile

    expect([profile.bytesize, Digest::SHA256.hexdigest(profile)])
      .to eq([940, "ce0caee9506116ea94d7367d646f7fd6d0b7e82feb8d1f3de4edb3ba57bae07e"])
  end
end
