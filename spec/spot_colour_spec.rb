# frozen_string_literal: true

RSpec.describe JXL::Features::SpotColour do
  it "renders spot colour into a grayscale channel" do
    depth = JXL::Headers::BitDepth.new(floating_point: false, bits_per_sample: 8, exponent_bits: 0)
    spot = JXL::Headers::ExtraChannel.new(type: 2, bit_depth: depth, dim_shift: 0, name: "spot",
                                          alpha_associated: false, spot_colour: [0.75, 0.5, 0.25, 0.5],
                                          cfa_channel: nil)
    metadata = JXL::Headers::ImageMetadata.defaults.with(
      extra_channels: [spot],
      colour_encoding: JXL::Headers::ColourEncoding.new(**JXL::Headers::ColourEncoding::DEFAULT, colour_space: 1)
    )
    image = JXL::Image.new(width: 1, height: 1,
                           channels: [JXL::Plane.new(1, 1, 0.25), JXL::Plane.new(1, 1, 1.0)], metadata:)

    rendered = described_class.apply(image)

    expect(rendered.channels.map(&:data)).to eq([[0.5], [1.0]])
  end

  it "renders every conformance spot channel in order" do
    path = "/private/tmp/jxl-conformance/testcases/spot/input.jxl"
    skip "conformance corpus is unavailable" unless File.file?(path)

    image = JXL.decode(File.binread(path))

    actual = image.channels.first(3).map { _1[128, 128] }
    expected = [0.196044921875, 0.39208984375, 0.587890625]
    actual.zip(expected).each { |value, reference| expect(value).to be_within(0.001).of(reference) }
  end
end
