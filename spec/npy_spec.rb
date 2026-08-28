# frozen_string_literal: true

require "tempfile"

RSpec.describe JXL::IO::NPY do
  it "round-trips a little-endian float array" do
    Tempfile.create(["jxl", ".npy"]) do |file|
      described_class.dump(file.path, [2, 2], [0.0, 1.5, -2.25, 4.0])
      expect(described_class.load(file.path)).to eq([[2, 2], [0.0, 1.5, -2.25, 4.0]])
    end
  end

  it "rejects unsupported and malformed input" do
    Tempfile.create(["jxl", ".npy"]) do |file|
      File.binwrite(file.path, "not numpy")
      expect { described_class.load(file.path) }.to raise_error(JXL::FormatError)
    end
    expect { described_class.dump("unused", [2], [1], descriptor: "<f4") }.to raise_error(ArgumentError)
  end

  it "writes every image frame with its native channel count" do
    metadata = JXL::Headers::ImageMetadata.defaults.with(xyb_encoded: false)
    frames = [0.25, 0.75].map do |value|
      planes = Array.new(3) { JXL::Plane.new(1, 1, value) }
      JXL::Frame.new(planes:, duration: 1, timecode: 0, name: "", blend_info: nil)
    end
    image = JXL::Image.new(width: 1, height: 1, channels: frames.last.planes, metadata:, frames:)

    Tempfile.create(["jxl-frames", ".npy"]) do |file|
      described_class.dump_image(file.path, image)
      expect(described_class.load(file.path)).to eq([[2, 1, 1, 3], [0.25, 0.25, 0.25, 0.75, 0.75, 0.75]])
    end
  end
end
