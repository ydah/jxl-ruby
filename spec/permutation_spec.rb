# frozen_string_literal: true

RSpec.describe JXL::Entropy::Permutation do
  it "decodes Lehmer codes" do
    expect(described_class.decode_lehmer([2, 0, 1, 0])).to eq([2, 0, 3, 1])
    expect(described_class.decode_lehmer([0, 0, 0, 0])).to eq([0, 1, 2, 3])
  end

  it "computes the eight permutation contexts" do
    expect((0..10).map { |value| described_class.context(value) }).to eq([0, 1, 2, 2, 3, 3, 3, 3, 4, 4, 4])
  end
end
