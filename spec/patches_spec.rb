# frozen_string_literal: true

RSpec.describe JXL::Features::Patches do
  it "applies additive patch blending" do
    blend = JXL::Features::PatchBlend.new(mode: 2, alpha_channel: 0, clamp: false)
    value = described_class.send(:blend, 0.25, 0.5, blend, [], [], nil)
    expect(value).to eq(0.75)
  end

  it "applies patches to grayscale frames" do
    metadata = JXL::Headers::ImageMetadata.defaults.with(
      colour_encoding: JXL::Headers::ImageMetadata.defaults.colour_encoding.with(colour_space: 1)
    )
    source = JXL::Image.new(width: 1, height: 1, channels: [JXL::Plane.new(1, 1, 0.5)], metadata:)
    reference = JXL::Features::PatchReference.new(frame: 0, x: 0, y: 0, width: 1, height: 1)
    blend = JXL::Features::PatchBlend.new(mode: 2, alpha_channel: 0, clamp: false)
    patch = JXL::Features::Patch.new(reference:, x: 0, y: 0, blends: [blend])
    target = [JXL::Plane.new(1, 1, 0.25)]

    expect(described_class.apply(target, [patch], [source], metadata).first.data).to eq([0.75])
  end

  it "rejects excessive patch positions before reading them" do
    decoder = Object.new
    decoder.define_singleton_method(:read_uint) { |_| 1024 }
    reference = JXL::Features::PatchReference.new(frame: 0, x: 0, y: 0, width: 1, height: 1)

    expect do
      described_class.send(:read_positions, decoder, [], reference, 1, 1, 0, 1024)
    end.to raise_error(JXL::ResourceLimitError, "too many patch positions")
  end

  it "keeps the source alpha during alpha-weighted addition" do
    blend = JXL::Features::PatchBlend.new(mode: 6, alpha_channel: 0, clamp: false)
    value = described_class.blend_value(0.25, 0.5, blend, [0, 0, 0, 0.25], [0, 0, 0, 0.5], nil,
                                        channel: 3)

    expect(value).to eq(0.25)
  end

  it "decodes the conformance patch dictionary" do
    path = "/private/tmp/jxl-conformance/testcases/patches/input.jxl"
    skip "conformance corpus is unavailable" unless File.file?(path)

    frames = JXL::Codestream::Reader.new(File.binread(path), max_pixels: 10_000_000).read_all_headers
    reference = JXL::Modular::Decoder.decode_parsed(frames.first, render: true)
    reader = JXL::Bit::Reader.new(frames.last.sections.first)
    global = JXL::VarDCT::LFGlobal.read(
      reader, frames.last.frame_header, frames.last.basic_info.metadata, references: [reference]
    )
    expect(global.patches.length).to eq(654)
    expect(global.patches.flat_map { _1.blends.map(&:mode) }.tally).to eq(2 => 654, 0 => 654)
  end
end
