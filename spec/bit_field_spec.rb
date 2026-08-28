# frozen_string_literal: true

RSpec.describe JXL::Bit::Field do
  def reader_for_bits(*bits)
    value = bits.each_with_index.sum { |bit, index| bit << index }
    JXL::Bit::Reader.new([value].pack("Q<"))
  end

  it "decodes U32 distributions" do
    distributions = [described_class.val(7), described_class.bits(3),
                     described_class.bits_offset(2, 10), described_class.val(99)]
    reader = reader_for_bits(0, 1, 1, 1)
    expect(described_class.u32(reader, *distributions)).to eq(13)
  end

  it "decodes the fixed U64 forms" do
    expect(described_class.u64(reader_for_bits(0, 0))).to eq(0)
    expect(described_class.u64(reader_for_bits(1, 0, 1, 1, 0, 0))).to eq(4)
    expect(described_class.u64(reader_for_bits(0, 1, 1))).to eq(18)
  end

  it "decodes finite half-precision floats and rejects infinity" do
    expect(described_class.f16(JXL::Bit::Reader.new([0x3C00].pack("v")))).to eq(1.0)
    expect { described_class.f16(JXL::Bit::Reader.new([0x7C00].pack("v"))) }.to raise_error(JXL::FormatError)
  end
end
