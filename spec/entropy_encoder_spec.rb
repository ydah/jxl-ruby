# frozen_string_literal: true

RSpec.describe JXL::Entropy::Encoder do
  it "writes values consumed by the prefix entropy decoder" do
    values = [0, 1, 2, 3, 17, 255, 65_535]
    writer = JXL::Bit::Writer.new
    described_class.new(values).write(writer)
    decoder = JXL::Entropy::Decoder.read(JXL::Bit::Reader.new(writer.bytes), 1)

    expect(values.map { decoder.read_uint(0) }).to eq(values)
    expect(decoder.final_state!).to be(true)
  end
end
