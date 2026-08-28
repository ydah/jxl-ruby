# frozen_string_literal: true

RSpec.describe JXL::Entropy::AliasTable do
  def reader(bits)
    value = bits.each_with_index.sum { |bit, index| bit << index }
    JXL::Bit::Reader.new([value].pack("Q<"))
  end

  it "maps exactly the requested number of ANS states to each symbol" do
    frequencies = [2048, 1024, 1024]
    table = described_class.new(frequencies, 2)
    occurrences = Array.new(frequencies.length, 0)
    offsets = frequencies.map { [] }
    4096.times do |state|
      symbol, offset, frequency = table.lookup(state)
      occurrences[symbol] += 1
      offsets[symbol] << offset
      expect(frequency).to eq(frequencies[symbol])
    end
    expect(occurrences).to eq(frequencies)
    expect(offsets.map(&:sort)).to eq(frequencies.map { |count| (0...count).to_a })
  end

  it "keeps a degenerate ANS state unchanged" do
    table = described_class.new([0, 4096], 2)
    4096.times do |state|
      symbol, offset, frequency = table.lookup(state)
      expect([symbol, offset, frequency]).to eq([1, state, 4096])
    end
  end

  it "creates flat histograms with an exact total" do
    expect(JXL::Entropy::Histogram.flat(3)).to eq([1366, 1365, 1365])
  end

  it "reads simple and flat histogram encodings" do
    expect(JXL::Entropy::Histogram.read(reader([1, 0, 1, 1, 0, 0, 1]))).to eq([0, 0, 0, 4096])
    expect(JXL::Entropy::Histogram.read(reader([0, 1, 1, 1, 0, 0, 0]))).to eq([1366, 1365, 1365])
  end
end
