# frozen_string_literal: true

RSpec.describe JXL::Render::Blender do
  let(:metadata) { JXL::Headers::ImageMetadata.defaults }
  let(:blend_class) { JXL::Headers::BlendInfo }

  def image(value, width: 2, height: 2)
    JXL::Image.new(width:, height:, metadata:,
                   channels: Array.new(3) { JXL::Plane.new(width, height, value) })
  end

  it "composites a cropped additive frame onto its reference" do
    frame = Struct.new(:blend, :extra_channel_blends, :origin_x, :origin_y)
                  .new(blend_class.new(mode: 1, alpha_channel: 0, clamp: false, source: 1), [], 1, 1)
    result = described_class.compose(image(0.25, width: 1, height: 1), frame, [nil, image(0.5)], 2, 2)

    expect(result.channels.first.data).to eq([0.5, 0.5, 0.5, 0.75])
  end
end
