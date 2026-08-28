# frozen_string_literal: true

RSpec.describe JXL::Codestream::Reader do
  %w[alpha_triangles bicycles delta_palette lz77_flower sunset_logo].each do |name|
    it "reads #{name} frame header and TOC" do
      path = "/private/tmp/jxl-conformance/testcases/#{name}/input.jxl"
      skip "conformance checkout unavailable" unless File.exist?(path)

      parsed = described_class.new(File.binread(path), max_pixels: 1_000_000_000).read_headers
      expect(parsed.frame_header.width).to be_positive
      expect(parsed.frame_header.height).to be_positive
      expect(parsed.toc.sizes).not_to be_empty
      expect(parsed.toc.total_size).to be_positive
    end
  end

  it "reads every reference and display frame" do
    path = "/private/tmp/jxl-conformance/testcases/bike/input.jxl"
    skip "conformance checkout unavailable" unless File.exist?(path)

    frames = described_class.new(File.binread(path), max_pixels: 1_000_000_000).read_all_headers
    expect(frames.length).to be > 1
    expect(frames.last.frame_header.last).to be(true)
    expect(frames.map { _1.frame_header.type }).to include(2)
  end

  it "uses reduced dimensions for progressive DC frames" do
    path = "/private/tmp/jxl-conformance/testcases/progressive/input.jxl"
    skip "conformance corpus is unavailable" unless File.file?(path)

    frames = described_class.new(File.binread(path), max_pixels: 1_000_000_000).read_all_headers

    expect(frames.map { [_1.frame_header.type, _1.frame_header.dc_level] }).to include([1, 1])
    dc = frames.find { _1.frame_header.type == 1 }.frame_header
    expect([dc.encoded_width, dc.encoded_height]).to eq([508, 338])
  end
end
