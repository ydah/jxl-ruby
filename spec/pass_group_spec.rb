# frozen_string_literal: true

RSpec.describe JXL::VarDCT::PassGroup do
  it "decodes all grayscale conformance AC coefficients" do
    path = "/private/tmp/jxl-conformance/testcases/grayscale/input.jxl"
    skip "conformance corpus is unavailable" unless File.file?(path)

    parsed = JXL::Codestream::Reader.new(File.binread(path)).read_headers
    reader = JXL::Bit::Reader.new(parsed.sections.first)
    global = JXL::VarDCT::LFGlobal.read(reader, parsed.frame_header)
    lf = JXL::VarDCT::LFGroup.read(reader, parsed.frame_header, parsed.basic_info.metadata, global)
    hf = JXL::VarDCT::HFGlobal.read(reader, parsed.frame_header, global, [lf])
    group = described_class.read(reader, parsed.frame_header, global, lf, hf)

    expect(group.blocks.length).to eq(lf.strategy_first.count(true))
    expect(group.blocks.sum { _1.coefficients.sum { |channel| channel.count(&:nonzero?) } }).to be_positive
    expect(reader.overrun?).to be(false)
  end

  it "adds coefficients from progressive passes" do
    strategy = JXL::VarDCT::AcStrategy[0]
    block = lambda do |value|
      coefficients = Array.new(3) { Array.new(64, value) }
      JXL::VarDCT::QuantizedBlock.new(x: 2, y: 3, strategy:, coefficients:)
    end

    merged = described_class.merge([described_class.new(blocks: [block.call(4)]),
                                    described_class.new(blocks: [block.call(-1)])])

    expect(merged.blocks.first.coefficients).to eq(Array.new(3) { Array.new(64, 3) })
  end
end
