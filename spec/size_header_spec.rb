# frozen_string_literal: true

RSpec.describe JXL::Headers::SizeHeader do
  it "reads the current conformance size header" do
    path = "/private/tmp/jxl-conformance/testcases/alpha_triangles/input.jxl"
    skip "conformance checkout unavailable" unless File.exist?(path)

    codestream = File.binread(path)
    reader = JXL::Bit::Reader.new(codestream, 2)
    expect(described_class.read(reader)).to eq(described_class.new(width: 1024, height: 1024))
  end

  it "enforces the caller pixel limit before image allocation" do
    path = "/private/tmp/jxl-conformance/testcases/alpha_triangles/input.jxl"
    skip "conformance checkout unavailable" unless File.exist?(path)

    reader = JXL::Bit::Reader.new(File.binread(path), 2)
    expect { described_class.read(reader, max_pixels: 100) }.to raise_error(JXL::ResourceLimitError)
  end
end
