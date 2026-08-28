# frozen_string_literal: true

RSpec.describe "VarDCT global fields" do
  def reader(bits)
    bytes = Array.new((bits.length + 7) / 8, 0)
    bits.each_with_index { |bit, index| bytes[index / 8] |= bit << (index % 8) }
    JXL::Bit::Reader.new(bytes.pack("C*"))
  end

  it "uses the normative default DC weights" do
    expect(JXL::VarDCT::Dequant.read_dc(reader([1])).dc).to eq([1.0 / 4096, 1.0 / 512, 1.0 / 256])
  end

  it "loads all normative default AC matrices" do
    dequant = JXL::VarDCT::Dequant.new
    expect(JXL::VarDCT::Dequant.default_tables.length).to eq(394_752)
    expect(dequant.matrix(JXL::VarDCT::AcStrategy[0], 0).first).to be_within(1e-12).of(0.00031746033346280456)
    expect(dequant.matrix(JXL::VarDCT::AcStrategy[26], 2).last).to be_within(1e-12).of(0.004526852630078793)
  end

  it "constructs parametric AC matrices" do
    identity = JXL::VarDCT::Dequant.send(:identity_weights, Array.new(3) { [64.0, 128.0, 256.0] })
    radial = JXL::VarDCT::Dequant.send(:dct_weights, 8, 16,
                                       [1, [[64.0], [32.0], [16.0]]])

    expect(identity.first(10).values_at(0, 1, 8, 9)).to eq([64.0, 128.0, 128.0, 256.0])
    expect(radial.each_slice(128).map(&:uniq)).to eq([[64.0], [32.0], [16.0]])
  end

  it "derives global and DC quantization scales" do
    quantizer = JXL::VarDCT::Quantizer.new(global_scale: 8192, quant_dc: 16)
    expect(quantizer.scale).to eq(0.125)
    expect(quantizer.inverse_dc).to eq(0.5)
    expect(quantizer.dc_steps(JXL::VarDCT::Dequant.new)).to eq([1.0 / 8192, 1.0 / 1024, 1.0 / 512])
  end

  it "maps default block contexts with channel swapping" do
    map = JXL::VarDCT::BlockContextMap.read(reader([1]))
    expect([map.context(0, 1, 0, 0), map.context(0, 1, 0, 1), map.context(0, 1, 0, 2)]).to eq([7, 0, 7])
  end

  it "uses the default chroma correlations" do
    correlation = JXL::VarDCT::ChromaFromLuma.read_dc(reader([1]))
    expect(correlation.dc_factors).to eq([0.0, 0.0, 1.0])
  end
end
