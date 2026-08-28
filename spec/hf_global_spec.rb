# frozen_string_literal: true

RSpec.describe JXL::VarDCT::HFGlobal do
  it "decodes the grayscale conformance AC tables" do
    path = "/private/tmp/jxl-conformance/testcases/grayscale/input.jxl"
    skip "conformance corpus is unavailable" unless File.file?(path)

    parsed = JXL::Codestream::Reader.new(File.binread(path)).read_headers
    reader = JXL::Bit::Reader.new(parsed.sections.first)
    global = JXL::VarDCT::LFGlobal.read(reader, parsed.frame_header)
    group = JXL::VarDCT::LFGroup.read(reader, parsed.frame_header, parsed.basic_info.metadata, global)
    hf = described_class.read(reader, parsed.frame_header, global, [group])

    expect(hf.histogram_count).to eq(1)
    expect(hf.passes.length).to eq(1)
    expect(hf.passes[0].orders.keys).to include([0, 0], [6, 2])
    expect(reader.bits_read).to be < parsed.sections.first.bytesize * 8
  end
end
