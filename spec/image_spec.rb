# frozen_string_literal: true

RSpec.describe JXL::Image do
  let(:metadata) { JXL::Headers::ImageMetadata.defaults.with(xyb_encoded: false) }

  it "exports grayscale pixels as RGBA8" do
    image = described_class.new(width: 1, height: 1, channels: [JXL::Plane.new(1, 1, 0.5)], metadata:)

    expect(image.to_rgba8.bytes).to eq([128, 128, 128, 255])
  end

  it "retains decoded frame timing" do
    frame = JXL::Frame.new(planes: [], duration: 3, timecode: 7, name: "frame", blend_info: nil)
    image = described_class.new(width: 0, height: 0, channels: [], metadata:, frames: [frame])

    expect(image.frames.first.duration).to eq(3)
  end
end
