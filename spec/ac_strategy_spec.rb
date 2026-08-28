# frozen_string_literal: true

RSpec.describe JXL::VarDCT::AcStrategy do
  it "maps all JPEG XL strategy dimensions" do
    expect(described_class[0].to_h).to include(name: :dct8x8, blocks_x: 1, blocks_y: 1)
    expect(described_class[10].to_h).to include(name: :dct32x16, blocks_x: 2, blocks_y: 4)
    expect(described_class[26].to_h).to include(name: :dct128x256, blocks_x: 32, blocks_y: 16)
  end

  it "rejects reserved strategies" do
    expect { described_class[27] }.to raise_error(JXL::CorruptError, "invalid AC strategy")
  end

  it "computes the normative natural coefficient order" do
    expect(described_class[0].natural_order.first(12)).to eq([0, 1, 8, 16, 9, 2, 3, 10, 17, 24, 32, 25])
    expect(described_class[10].natural_order.sort).to eq((0...512).to_a)
  end
end
