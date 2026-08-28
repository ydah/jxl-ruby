# frozen_string_literal: true

RSpec.describe JXL::DCT do
  it "uses the JPEG XL scaled DC coefficient" do
    coefficients = Array.new(64, 0.0)
    coefficients[0] = 3.25
    expect(described_class.idct2d(coefficients, 8, 8)).to all(be_within(1e-12).of(3.25))
  end

  it "round-trips rectangular blocks" do
    samples = Array.new(32) { |i| Math.sin(i * 0.7) }
    restored = described_class.idct2d(described_class.dct2d(samples, 8, 4), 8, 4)
    expect(restored.zip(samples).map { |actual, expected| (actual - expected).abs }.max).to be < 1e-12
  end

  it "computes JPEG XL low-frequency resampling scales" do
    expect(described_class.resample_scale(2, 16, 1)).to be_within(1e-12).of(1.1089373535927318)
  end
end
