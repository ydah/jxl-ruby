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
end
