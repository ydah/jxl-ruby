# frozen_string_literal: true

RSpec.describe JXL::Entropy::Decoder do
  def reader(bits)
    bytes = Array.new((bits.length + 7) / 8, 0)
    bits.each_with_index { |bit, index| bytes[index / 8] |= bit << (index % 8) }
    JXL::Bit::Reader.new(bytes.pack("C*"))
  end

  it "decodes a degenerate prefix stream" do
    # LZ77 off, prefix mode, split exponent 15, one-symbol alphabet.
    decoder = described_class.read(reader([0, 1, 1, 1, 1, 1, 0]), 1)
    expect(Array.new(4) { decoder.read_uint(0) }).to eq([0, 0, 0, 0])
    expect(decoder.final_state!).to be(true)
  end

  it "decodes a degenerate ANS stream without changing the final state" do
    bits = [0, 0, 0, 0, 1, 0, 1, 1, 0, 0]
    bits.concat(32.times.map { |index| (0x13_0000 >> index) & 1 })
    decoder = described_class.read(reader(bits), 1)
    expect(Array.new(4) { decoder.read_uint(0) }).to eq([0, 0, 0, 0])
    expect(decoder.final_state!).to be(true)
  end
end
