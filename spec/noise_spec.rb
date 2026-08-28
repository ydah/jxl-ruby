# frozen_string_literal: true

RSpec.describe JXL::Features::Noise do
  it "keeps the xorshift state reproducible and within 64 bits" do
    first = described_class::Random.new(0, 0, 0, 0).fill
    second = described_class::Random.new(0, 0, 0, 0).fill
    expect(first).to eq(second)
    expect(first).to all(be_between(0, (1 << 64) - 1))
  end

  it "does nothing for an empty noise model" do
    channels = Array.new(3) { JXL::Plane.new(2, 2, 0.25) }
    expect(described_class.apply(channels, Array.new(8, 0.0), nil)).to equal(channels)
  end

  it "matches the noise conformance image at its borders" do
    path = "/private/tmp/jxl-conformance/testcases/noise/input.jxl"
    skip "conformance corpus is unavailable" unless File.file?(path)

    image = JXL.decode(File.binread(path))
    expected = [[0, 0, [149, 150, 131]], [499, 605, [80, 77, 78]]]
    expected.each do |x, y, rgb|
      image.channels.zip(rgb).each { |plane, value| expect(plane[x, y]).to be_within(0.004).of(value / 255.0) }
    end
  end
end
