# frozen_string_literal: true

RSpec.describe JXL::Entropy::PrefixCode do
  def reader(bits)
    value = bits.each_with_index.sum { |bit, index| bit << index }
    JXL::Bit::Reader.new([value].pack("Q<"))
  end

  it "decodes canonical least-significant-bit-first codes" do
    code = described_class.from_code_lengths([1, 2, 3, 3])
    expect(code.read(reader([0]))).to eq(0)
    expect(code.read(reader([1, 0]))).to eq(1)
    expect(code.read(reader([1, 1, 0]))).to eq(2)
    expect(code.read(reader([1, 1, 1]))).to eq(3)
  end

  it "reads a simple two-symbol code" do
    # simple marker 01, one additional symbol, symbols 2 and 1 using two bits each, then code 1.
    code = described_class.read(reader([1, 0, 1, 0, 0, 1, 1]), 4)
    expect(code.read(reader([1]))).to eq(2)
  end

  it "rejects incomplete codes" do
    expect { described_class.from_code_lengths([2, 2]) }.to raise_error(JXL::CorruptError)
  end
end
