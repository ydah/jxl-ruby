# frozen_string_literal: true

RSpec.describe JXL::VarDCT::Reconstructor do
  it "reconstructs the grayscale conformance DCT planes" do
    path = "/private/tmp/jxl-conformance/testcases/grayscale/input.jxl"
    skip "conformance corpus is unavailable" unless File.file?(path)

    parsed = JXL::Codestream::Reader.new(File.binread(path)).read_headers
    reader = JXL::Bit::Reader.new(parsed.sections.first)
    global = JXL::VarDCT::LFGlobal.read(reader, parsed.frame_header)
    lf = JXL::VarDCT::LFGroup.read(reader, parsed.frame_header, parsed.basic_info.metadata, global)
    hf = JXL::VarDCT::HFGlobal.read(reader, parsed.frame_header, global, [lf])
    pass = JXL::VarDCT::PassGroup.read(reader, parsed.frame_header, global, lf, hf)
    planes = described_class.reconstruct(parsed.frame_header, global, lf, pass)

    expect(planes.map { [_1.width, _1.height] }).to eq(Array.new(3) { [200, 200] })
    expect(planes.flat_map(&:data)).to all(be_finite)
    expect(planes[1].data.minmax).to(satisfy { |min, max| min < max })
  end

  it "decodes the grayscale conformance image through the public API" do
    path = "/private/tmp/jxl-conformance/testcases/grayscale/input.jxl"
    skip "conformance corpus is unavailable" unless File.file?(path)

    image = JXL.decode(File.binread(path))
    expect([image.width, image.height, image.channels.length]).to eq([200, 200, 1])
    expect(image.channels.flat_map(&:data)).to all(be_between(-0.1, 1.1))
  end

  it "decodes a raw JPEG quantization table" do
    path = "/private/tmp/jxl-conformance/testcases/grayscale_jpeg/input.jxl"
    skip "conformance corpus is unavailable" unless File.file?(path)

    image = JXL.decode(File.binread(path))

    expect([image.width, image.height, image.num_color_channels]).to eq([200, 200, 1])
  end

  it "decodes subsampled YCbCr" do
    path = "/private/tmp/jxl-conformance/testcases/cafe/input.jxl"
    skip "conformance corpus is unavailable" unless File.file?(path)

    image = JXL.decode(File.binread(path))

    expect([image.width, image.height, image.channels.length]).to eq([1280, 1600, 3])
  end

  it "reconstructs each small transform from a DC coefficient" do
    [1, 2, 3, 12, 13, 14, 15, 16, 17].each do |id|
      strategy = JXL::VarDCT::AcStrategy[id]
      coefficients = Array.new(64, 0.0)
      coefficients[0] = 0.25
      pixels = described_class.send(:transform, coefficients, strategy)
      expect(pixels.length).to eq(64)
      expect(pixels.sum / 64).to be_within(1e-12).of(0.25)
    end
  end
end
