# frozen_string_literal: true

RSpec.describe JXL::Headers::ColourEncoding do
  it "rejects invalid colour-space enums at the input boundary" do
    writer = JXL::Bit::Writer.new
    writer.write(1, 0).write(1, 1)
    JXL::Bit::Field.write_u32(writer, 4, *described_class::ENUM)

    expect { described_class.read(JXL::Bit::Reader.new(writer.bytes)) }
      .to raise_error(JXL::CorruptError, "invalid colour space")
  end
end
