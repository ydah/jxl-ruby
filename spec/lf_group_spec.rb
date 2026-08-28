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

  it "joins multiple DC groups into the frame grid" do
    make_group = lambda do |value, y|
      plane = JXL::Plane.new(2, 1, value)
      described_class.new(dc: Array.new(3) { JXL::Plane.new(2, 1, value) }, quant_dc: plane,
                          strategies: [nil, nil], strategy_first: [false, false], quant_field: plane,
                          sharpness: plane, ytox_map: JXL::Plane.new(1, 1), ytob_map: JXL::Plane.new(1, 1),
                          used_strategies: [], x: 0, y:)
    end
    frame = Struct.new(:blocks_width, :blocks_height, :chroma_subsampling).new(2, 2, Array.new(3) { [0, 0] })

    merged = described_class.merge([make_group.call(3, 0), make_group.call(7, 1)], frame)

    expect(merged.quant_field.data).to eq([3, 3, 7, 7])
    expect(merged.dc.first.data).to eq([3, 3, 7, 7])
  end

  it "adaptively smooths small DC discontinuities" do
    plane = JXL::Plane.new(3, 3)
    plane[1, 1] = 0.1
    group = described_class.new(dc: Array.new(3) { JXL::Plane.new(3, 3).tap { _1[1, 1] = 0.1 } },
                                quant_dc: plane, strategies: [], strategy_first: [], quant_field: plane,
                                sharpness: plane, ytox_map: plane, ytob_map: plane,
                                used_strategies: [], x: 0, y: 0)

    described_class.smooth!(group, [1.0, 1.0, 1.0])

    expect(group.dc.map { _1[1, 1] }).to all(be_within(1e-12).of(0.005_226_273_532_324_18))
    expect(group.dc.map { _1[0, 0] }).to eq([0, 0, 0])
  end
end
