# frozen_string_literal: true

RSpec.describe JXL::Bit::Reader do
  it "reads least-significant bits first across byte boundaries" do
    reader = described_class.new("\xAB\xCD".b)
    expect([reader.read(4), reader.read(4), reader.read(8)]).to eq([0xB, 0xA, 0xCD])
    expect { reader.close! }.not_to raise_error

    reader = described_class.new("\xFF\x00".b)
    expect(reader.read(12)).to eq(0x0FF)
  end

  it "returns zero beyond the input and reports truncation at close" do
    reader = described_class.new("\x01".b)
    expect(reader.read(16)).to eq(1)
    expect(reader).to be_overrun
    expect { reader.close! }.to raise_error(JXL::TruncatedError)
  end

  it "validates byte padding" do
    reader = described_class.new("\x01".b)
    reader.read(1)
    expect { reader.zero_pad_to_byte }.not_to raise_error

    reader = described_class.new("\x03".b)
    reader.read(1)
    expect { reader.zero_pad_to_byte }.to raise_error(JXL::CorruptError)
  end
end
