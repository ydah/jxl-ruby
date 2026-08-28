# frozen_string_literal: true

RSpec.describe JXL::Render::Orientation do
  let(:plane) { JXL::Plane.new(2, 3).tap { _1.data.replace((1..6).to_a) } }

  it "maps all EXIF orientations" do
    expected = {
      1 => [1, 2, 3, 4, 5, 6], 2 => [2, 1, 4, 3, 6, 5],
      3 => [6, 5, 4, 3, 2, 1], 4 => [5, 6, 3, 4, 1, 2],
      5 => [1, 3, 5, 2, 4, 6], 6 => [5, 3, 1, 6, 4, 2],
      7 => [6, 4, 2, 5, 3, 1], 8 => [2, 4, 6, 1, 3, 5]
    }
    expected.each do |orientation, values|
      metadata = JXL::Headers::ImageMetadata.defaults.with(orientation:)
      image = JXL::Image.new(width: 2, height: 3, channels: [plane], metadata:)
      output = described_class.apply(image)
      expect(output.channels[0].data).to eq(values)
      expect([output.width, output.height]).to eq(orientation >= 5 ? [3, 2] : [2, 3])
    end
  end
end
