# frozen_string_literal: true

RSpec.describe JXL::Entropy::HybridUint do
  def bit_reader(value, bits)
    JXL::Bit::Reader.new(Array.new((bits + 7) / 8) { |i| (value >> (i * 8)) & 0xFF }.pack("C*"))
  end

  it "round-trips every valid configuration" do
    0.upto(7) do |split|
      0.upto(split) do |msb|
        0.upto(split - msb) do |lsb|
          config = described_class.new(split_exponent: split, msb_in_token: msb, lsb_in_token: lsb)
          [0, 1, (1 << split) - 1, 1 << split, 255, 65_535].uniq.each do |value|
            token, bit_count, bits = config.encode(value)
            expect(config.decode(token, bit_reader(bits, bit_count))).to eq(value)
          end
        end
      end
    end
  end

  it "rejects invalid configurations" do
    expect do
      described_class.new(split_exponent: 2, msb_in_token: 2, lsb_in_token: 1)
    end.to raise_error(JXL::CorruptError)
  end
end
