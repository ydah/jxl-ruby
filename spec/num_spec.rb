# frozen_string_literal: true

RSpec.describe JXL::Num do
  describe ".cdiv" do
    it "truncates toward zero for every sign combination" do
      expect([described_class.cdiv(7, 3), described_class.cdiv(-7, 3),
              described_class.cdiv(7, -3), described_class.cdiv(-7, -3)]).to eq([2, -2, -2, 2])
    end
  end

  it "implements fixed-width integer conversion" do
    expect(described_class.u32(-1)).to eq(0xFFFF_FFFF)
    expect(described_class.i32(0xFFFF_FFFF)).to eq(-1)
    expect(described_class.i32(0x8000_0000)).to eq(-2_147_483_648)
  end

  it "round-trips the signed mapping" do
    (-100..100).each do |value|
      expect(described_class.unpack_signed(described_class.pack_signed(value))).to eq(value)
    end
  end

  it "computes integer ceilings" do
    expected = [0, 1, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 4, 4, 4, 4, 5]
    expect((1..17).map { |value| described_class.ceil_log2(value) }).to eq(expected)
    expect(described_class.ceil_div(10, 3)).to eq(4)
    expect(described_class.ceil_div(-10, 3)).to eq(-3)
  end
end
