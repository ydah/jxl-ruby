# frozen_string_literal: true

RSpec.describe JXL::Color::YCbCr do
  it "converts neutral full-range JFIF samples" do
    frame = Struct.new(:chroma_subsampling, :encoded_width, :encoded_height)
                  .new(Array.new(3) { [0, 0] }, 1, 1)
    channels = [JXL::Plane.new(1, 1, 0.0), JXL::Plane.new(1, 1, 0.0), JXL::Plane.new(1, 1, 0.0)]

    expect(described_class.to_rgb(channels, frame).map { _1[0, 0] }).to all(be_within(1e-12).of(128.0 / 255))
  end
end
