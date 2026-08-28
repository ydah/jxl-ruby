# frozen_string_literal: true

RSpec.describe JXL::Color do
  it "inverts neutral default XYB and applies the sRGB transfer function" do
    transform = JXL::Headers::CustomTransform.send(:default_opsin)
    channels = Array.new(3) { JXL::Plane.new(1, 1) }
    neutral = Math.cbrt(0.18 + 0.0037930732552754493) - Math.cbrt(0.0037930732552754493)
    channels[1][0, 0] = channels[2][0, 0] = neutral
    linear = JXL::Color::Opsin.to_linear(channels, transform)
    encoded = JXL::Color::Transfer.from_linear!(linear, 13)

    expect(encoded.map { _1[0, 0] }).to all(be_between(0.45, 0.47))
  end
end
