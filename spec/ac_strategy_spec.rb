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
end
