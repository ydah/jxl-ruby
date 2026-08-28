# frozen_string_literal: true

RSpec.describe JXL::Features::Upsampling do
  it "preserves a constant plane at every supported factor" do
    [2, 4, 8].each do |factor|
      weights = described_class.send(:default_weights)[factor.bit_length - 2]
      output = described_class.upsample(JXL::Plane.new(2, 3, 0.25), factor, weights)
      expect(output.data).to all(be_within(1e-7).of(0.25))
    end
  end

  it "clamps ringing to the source neighbourhood" do
    source = JXL::Plane.new(2, 2)
    source[0, 0] = 1.0
    weights = described_class.send(:default_weights).first
    expect(described_class.upsample(source, 2, weights).data).to all(be_between(0.0, 1.0))
  end
end
