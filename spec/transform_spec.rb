# frozen_string_literal: true

RSpec.describe JXL::Modular::TransformOps do
  def transform(id:, begin_channel: nil, rct_type: nil, squeezes: [])
    JXL::Modular::Transform.new(id:, begin_channel:, rct_type:, num_channels: nil, num_colors: nil,
                                num_deltas: nil, predictor: nil, squeezes:)
  end

  it "inverts all 42 reversible colour transforms" do
    original = [23, -11, 42]
    42.times do |rct_type|
      permutation = rct_type / 7
      order = [permutation % 3, (permutation + 1 + (permutation / 3)) % 3,
               (permutation + 2 - (permutation / 3)) % 3]
      first, second, third = order.map { original[_1] }
      type = rct_type % 7
      if type == 6
        second = first - third
        temporary = third + (second >> 1)
        third = original[order[1]] - temporary
        first = temporary + (third >> 1)
      else
        second -= first if (type >> 1) == 1
        second -= (first + third) >> 1 if (type >> 1) == 2
        third -= first if type.odd?
      end
      channels = [first, second, third].map { JXL::Plane.new(1, 1, _1) }
      JXL::Modular::Decoder.send(:inverse_rct!, channels, transform(id: 0, begin_channel: 0, rct_type:))
      expect(channels.map { _1[0, 0] }).to eq(original)
    end
  end

  it "restores a horizontally squeezed channel" do
    squeeze = JXL::Modular::Squeeze.new(horizontal: true, in_place: true, begin_channel: 0, num_channels: 1)
    channels = [JXL::Plane.new(2, 1, 5), JXL::Plane.new(2, 1, 0)]
    described_class.send(:inverse_squeeze!, channels, [squeeze])
    expect(channels.one?).to be(true)
    expect(channels.first.data).to eq([5, 5, 5, 5])
  end
end
