# frozen_string_literal: true

RSpec.describe JXL::Modular::Weighted do
  let(:header) { JXL::Modular::WeightedHeader.new(p: [16, 10, 7, 7, 7, 0, 0], weights: [13, 12, 12, 12]) }

  it "updates its prediction from reconstructed pixels" do
    plane = JXL::Plane.new(2, 2)
    weighted = described_class.new(header, 2)
    expect(weighted.predict(plane, 0, 0)).to eq(0)
    plane[0, 0] = 8
    weighted.update(8, 0)
    expect(weighted.predict(plane, 1, 0)).to eq(8)
    plane[1, 0] = 10
    weighted.update(10, 1)
    expect(weighted.predict(plane, 0, 1)).to be_between(8, 10)
  end
end
