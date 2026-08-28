# frozen_string_literal: true

RSpec.describe JXL::Modular::Decoder do
  it "assigns Modular channel shifts to progressive passes" do
    passes = JXL::Headers::Passes.new(count: 2, shifts: [0, 0], downsamples: [4], last_passes: [0])
    expect(2.times.map { described_class.send(:pass_shift_range, passes, _1) }).to eq([[2, 2], [0, 1]])
  end

  it "upsamples a rendered grayscale frame" do
    metadata = JXL::Headers::ImageMetadata.defaults.with(
      colour_encoding: JXL::Headers::ImageMetadata.defaults.colour_encoding.with(colour_space: 1),
      xyb_encoded: false
    )
    frame = JXL::Headers::FrameHeader.send(:defaults, metadata, 2, 2).with(
      encoding: :modular, colour_transform: :none, upsampling: 2, width: 2, height: 2
    )
    image = JXL::Image.new(width: 1, height: 1, channels: [JXL::Plane.new(1, 1, 128)], metadata:)
    dequant = JXL::VarDCT::Dequant.new
    transform = JXL::Headers::CustomTransform::TransformData.new(opsin: nil, weights: Array.new(3))

    output = described_class.send(:render_image, image, frame, dequant, transform)
    expect([output.width, output.height, output.channels.length, output.channels.first.data.length])
      .to eq([2, 2, 1, 4])
  end

  it "decodes the alpha_triangles modular frame" do
    path = "/private/tmp/jxl-conformance/testcases/alpha_triangles/input.jxl"
    skip "conformance checkout unavailable" unless File.exist?(path)

    image = described_class.decode(File.binread(path), max_pixels: 2_000_000)
    expect([image.width, image.height, image.channels.length]).to eq([1024, 1024, 4])
    expect(image.channels.map { |plane| plane.data.minmax }).to eq([[-256, 767], [0, 511],
                                                                    [-257, 767], [0, 511]])
    expect(image.channels.map { |plane| plane[512, 0] }).to eq([0, 256, 511, 511])
    expect(image.channels.map { |plane| plane[511, 511] }).to eq([255, 255, 255, 511])
  end

  it "decodes the weighted LZ77 flower" do
    path = "/private/tmp/jxl-conformance/testcases/lz77_flower/input.jxl"
    skip "conformance checkout unavailable" unless File.exist?(path)

    image = described_class.decode(File.binread(path))
    expect([image.width, image.height, image.channels.length]).to eq([834, 244, 3])
    expect(image.channels.map { |plane| plane.data.minmax }).to eq([[0, 255], [0, 255], [0, 255]])
    expect(image.channels.map { |plane| plane[400, 100] }).to eq([125, 130, 29])
  end

  it "decodes implicit delta palettes" do
    path = "/private/tmp/jxl-conformance/testcases/delta_palette/input.jxl"
    skip "conformance checkout unavailable" unless File.exist?(path)

    image = described_class.decode(File.binread(path))
    expect([image.width, image.height, image.channels.length]).to eq([555, 751, 3])
    expect(image.channels.map { |plane| plane[0, 0] }).to eq([112, 112, 112])
    expect(image.channels.map { |plane| plane[554, 750] }).to eq([103, 79, 68])
  end

  it "restores binary32 samples" do
    path = "/private/tmp/jxl-conformance/testcases/lossless_pfm/input.jxl"
    skip "conformance checkout unavailable" unless File.exist?(path)

    image = described_class.decode(File.binread(path), max_pixels: 1_000_000)
    expected = [0.0003200000210199505, 0.004000000189989805, -0.008000016212463379]
    expect(image.channels.map { |plane| plane[250, 250] }).to eq(expected)
  end

  it "decodes a progressive DC frame at its reduced dimensions" do
    path = "/private/tmp/jxl-conformance/testcases/progressive/input.jxl"
    skip "conformance corpus is unavailable" unless File.file?(path)

    frames = JXL::Codestream::Reader.new(File.binread(path), max_pixels: 100_000_000).read_all_headers
    image = described_class.decode_parsed(frames.find { _1.frame_header.type == 1 }, render: true)

    expect([image.width, image.height]).to eq([508, 338])
    expect(image.channels.map { [_1.width, _1.height] }).to eq(Array.new(3) { [508, 338] })
  end
end
