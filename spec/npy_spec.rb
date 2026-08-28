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
end
