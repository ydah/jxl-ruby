# frozen_string_literal: true

RSpec.describe JXL::Filter::Gaborish do
  it "preserves a constant plane" do
    plane = JXL::Plane.new(3, 3, 0.25)
    output = described_class.convolve(plane, [0.1, 0.05])
    expect(output.data).to all(be_within(1e-15).of(0.25))
  end

  it "uses a symmetric border for a corner impulse" do
    plane = JXL::Plane.new(2, 2)
    plane[0, 0] = 1.0
    output = described_class.convolve(plane, [0.1, 0.05])
    expect(output[0, 0]).to be > output[1, 1]
    expect(output.data.sum).to be_within(1e-15).of(1.0)
  end
end
