# frozen_string_literal: true

RSpec.describe JXL::Bit::Writer do
  it "writes LSB-first fields that the reader consumes" do
    bytes = described_class.new.write(3, 5).write(10, 0x2AB).bytes
    reader = JXL::Bit::Reader.new(bytes)

    expect(reader.read(3)).to eq(5)
    expect(reader.read(10)).to eq(0x2AB)
    expect(reader.read(3)).to eq(0)
  end

  it "rejects values wider than their fields" do
    expect { described_class.new.write(3, 8) }.to raise_error(ArgumentError, "value does not fit")
  end
end
