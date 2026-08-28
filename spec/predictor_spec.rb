# frozen_string_literal: true

RSpec.describe JXL::Modular::Predictor do
  it "implements the non-weighted predictors at image edges" do
    plane = JXL::Plane.new(3, 2)
    plane[0, 0] = 2
    plane[1, 0] = 4
    plane[0, 1] = 8
    expect(described_class.predict(1, plane, 0, 0)).to eq(0)
    expect(described_class.predict(2, plane, 1, 1)).to eq(4)
    expect(described_class.predict(5, plane, 1, 1)).to eq(8)
    expect(described_class.predict(8, plane, 1, 1)).to eq(2)
  end

  it "derives properties from a previous matching channel" do
    plane = JXL::Plane.new(2, 1)
    reference = JXL::Plane.new(2, 1)
    reference[0, 0] = 3
    reference[1, 0] = 5

    expect(described_class.properties(plane, 1, 0, channel: 1, references: [reference]).last(4)).to eq([5, 5, 2, 2])
  end
end
