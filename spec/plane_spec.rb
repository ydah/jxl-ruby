# frozen_string_literal: true

RSpec.describe JXL::Plane do
  subject(:plane) { described_class.new(3, 2) }

  it "stores pixels in a flat row-major array" do
    plane[2, 1] = 7
    expect(plane[2, 1]).to eq(7)
    expect(plane.raw).to eq([0, 0, 0, 0, 0, 7])
  end

  it "rejects invalid dimensions and coordinates" do
    expect { described_class.new(-1, 2) }.to raise_error(ArgumentError)
    expect { plane[3, 0] }.to raise_error(IndexError)
    expect { plane[-1, 0] = 1 }.to raise_error(IndexError)
  end
end
