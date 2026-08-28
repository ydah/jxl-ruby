# frozen_string_literal: true

RSpec.describe JXL::Encoder do
  it "round-trips a lossless RGB image" do
    channels = [
      JXL::Plane.new(3, 2).tap { _1.data.replace([1, 40, 255, 8, 90, 120]) },
      JXL::Plane.new(3, 2).tap { _1.data.replace([2, 50, 240, 9, 80, 130]) },
      JXL::Plane.new(3, 2).tap { _1.data.replace([3, 60, 220, 7, 70, 140]) }
    ]
    image = JXL::Image.new(width: 3, height: 2, channels:, metadata: JXL::Headers::ImageMetadata.defaults)
    decoded = JXL.decode(described_class.new(image).encode)

    expect(decoded.channels.map { _1.data.map { |value| (value * 255).round } }).to eq(channels.map(&:data))
  end

  it "round-trips grouped images" do
    channels = Array.new(3) do |channel|
      JXL::Plane.new(1025, 1).tap do |plane|
        plane.data.map!.with_index { |_, index| (index + channel) & 255 }
      end
    end
    image = JXL::Image.new(width: 1025, height: 1, channels:, metadata: JXL::Headers::ImageMetadata.defaults)
    decoded = JXL.decode(described_class.new(image).encode)

    expect(decoded.channels.map { _1.data.map { |value| (value * 255).round } }).to eq(channels.map(&:data))
  end
end
