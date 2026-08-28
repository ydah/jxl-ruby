# frozen_string_literal: true

RSpec.describe JXL::VarDCT::LFGroup do
  it "decodes the grayscale conformance LF group" do
    path = "/private/tmp/jxl-conformance/testcases/grayscale/input.jxl"
    skip "conformance corpus is unavailable" unless File.file?(path)

    parsed = JXL::Codestream::Reader.new(File.binread(path)).read_headers
    reader = JXL::Bit::Reader.new(parsed.sections.first)
    global = JXL::VarDCT::LFGlobal.read(reader, parsed.frame_header)
    group = described_class.read(reader, parsed.frame_header, parsed.basic_info.metadata, global)

    expect(group.dc.map { [_1.width, _1.height] }).to eq(Array.new(3) { [25, 25] })
    expect(group.strategies.length).to eq(625)
    expect(group.used_strategies).to include(0, 4, 6, 10)
    expect(reader.bits_read).to eq(4381)
  end
end
