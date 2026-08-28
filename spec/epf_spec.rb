# frozen_string_literal: true

RSpec.describe JXL::Filter::EPF do
  let(:strategy_class) { Data.define(:blocks_x, :blocks_y) }
  let(:quantizer_class) { Data.define(:scale) }
  let(:global_class) { Data.define(:quantizer) }
  let(:group_class) { Data.define(:quant_field, :sharpness, :strategy_first, :strategies) }

  let(:loop_filter) do
    JXL::Headers::LoopFilter.new(
      gaborish: false, gaborish_weights: [], epf_iterations: 2,
      epf_sharpness: Array.new(8) { |index| index / 7.0 }, epf_channel_scale: [40.0, 5.0, 3.5],
      epf_zero_flush: [0.45, 0.6], epf_quant_mul: 0.46, epf_sigma_scale: [0.9, 6.5],
      epf_border_sad_mul: 2.0 / 3, epf_sigma_for_modular: 1.0
    )
  end
  let(:group) do
    group_class.new(quant_field: JXL::Plane.new(1, 1, 4), sharpness: JXL::Plane.new(1, 1, 3),
                    strategy_first: [true], strategies: [strategy_class.new(blocks_x: 1, blocks_y: 1)])
  end

  it "preserves constant planes" do
    channels = Array.new(3) { JXL::Plane.new(8, 8, 0.25) }
    output = described_class.apply(channels, loop_filter, global_class.new(quantizer_class.new(0.1)), group)
    expect(output.flat_map(&:data)).to all(be_within(1e-15).of(0.25))
  end

  it "fills sigma for every block covered by a transform" do
    wide = group_class.new(quant_field: JXL::Plane.new(2, 1, 4), sharpness: JXL::Plane.new(2, 1, 3),
                           strategy_first: [true, false],
                           strategies: Array.new(2) { strategy_class.new(blocks_x: 2, blocks_y: 1) })
    sigma = described_class.sigma_map(loop_filter, global_class.new(quantizer_class.new(0.1)), wide)
    expect(sigma.data).to contain_exactly(sigma[0, 0], sigma[0, 0])
    expect(sigma[0, 0]).to be_negative
  end

  it "uses the Modular sigma and leaves extra channels untouched" do
    channels = Array.new(3) { JXL::Plane.new(8, 8, 0.25) } << JXL::Plane.new(8, 8, 0.75)
    output = described_class.apply_modular(channels, loop_filter)
    expect(output.first(3).flat_map(&:data)).to all(be_within(1e-15).of(0.25))
    expect(output.last).to equal(channels.last)
  end

  it "filters replicated grayscale only once without changing the result" do
    grayscale = JXL::Plane.new(8, 8).tap { _1[4, 4] = 1.0 }
    replicated = Array.new(3, grayscale)
    separate = Array.new(3) { JXL::Plane.new(8, 8).tap { _1[4, 4] = 1.0 } }

    actual = described_class.apply_modular(replicated, loop_filter)
    expected = described_class.apply_modular(separate, loop_filter)

    actual.zip(expected).each { |plane, reference| expect(plane.data).to eq(reference.data) }
    expect(actual.map(&:object_id).uniq.length).to eq(1)
  end
end
