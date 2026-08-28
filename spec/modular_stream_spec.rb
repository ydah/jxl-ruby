# frozen_string_literal: true

RSpec.describe JXL::Modular::Stream do
  it "decodes a stream with a local MA tree" do
    values = [JXL::Num.pack_signed(10), JXL::Num.pack_signed(0)]
    entropy = JXL::Entropy::Encoder.new(values)
    writer = JXL::Bit::Writer.new
    writer.write(1, 0).write(1, 1) # local tree, default weighted predictor parameters
    JXL::Bit::Field.write_u32(writer, 0, JXL::Bit::Field.val(0), JXL::Bit::Field.val(1),
                              JXL::Bit::Field.bits_offset(4, 2), JXL::Bit::Field.bits_offset(8, 18))
    image = JXL::Image.new(width: 1, height: 1, channels: Array.new(3) { JXL::Plane.new(1, 1) },
                           metadata: JXL::Headers::ImageMetadata.defaults)
    JXL::Encoder.new(image).send(:write_tree, writer)
    entropy.write_header(writer)
    entropy.write_symbols(writer)

    state = JXL::Modular::StreamState.new(tree: nil, entropy: nil)
    result = described_class.decode(
      JXL::Bit::Reader.new(writer.bytes), [[2, 1]], state:, stream_id: 0, metadata: image.metadata
    )
    expect(result.channels.first.data).to eq([10, 10])
  end
end
