# frozen_string_literal: true

RSpec.describe JXL::Modular::MATree do
  let(:leaf) do
    JXL::Modular::MANode.new(property: -1, split_value: nil, left: nil, right: nil,
                             predictor: 5, offset: 2, multiplier: 1, context: 0)
  end

  it "looks up branches using the specified property" do
    other = leaf.with(context: 1)
    root = JXL::Modular::MANode.new(property: 2, split_value: 4, left: 1, right: 2,
                                    predictor: nil, offset: nil, multiplier: nil, context: nil)
    tree = described_class.new([root, leaf, other], 2)
    expect(tree.leaf([0, 0, 5]).context).to eq(0)
    expect(tree.leaf([0, 0, 4]).context).to eq(1)
  end

  it "prints a stable debug representation" do
    expect(described_class.new([leaf], 1).inspect_tree).to eq("0: leaf ctx=0 pred=5 offset=2 mul=1")
  end

  it "treats unavailable previous-channel properties as zero" do
    leaf = JXL::Modular::MANode.new(property: -1, split_value: nil, left: nil, right: nil,
                                    predictor: 0, offset: 0, multiplier: 1, context: 0)
    root = JXL::Modular::MANode.new(property: 19, split_value: -1, left: 1, right: 2,
                                    predictor: nil, offset: nil, multiplier: nil, context: nil)
    tree = described_class.new([root, leaf, leaf.with(context: 1)], 2)

    expect(tree.leaf([]).context).to eq(0)
  end
end
