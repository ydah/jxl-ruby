# frozen_string_literal: true

RSpec.describe JXL::Features::Splines do
  let(:path) { "/private/tmp/jxl-conformance/testcases/animation_spline/input.jxl" }

  it "decodes spline features from every animation frame" do
    skip "conformance corpus is unavailable" unless File.file?(path)

    parsed = JXL::Codestream::Reader.new(File.binread(path)).read_all_headers
    globals = parsed.map do |frame|
      JXL::VarDCT::LFGlobal.read(JXL::Bit::Reader.new(frame.sections.first), frame.frame_header,
                                 frame.basic_info.metadata)
    end

    expect(globals.length).to eq(60)
    expect(globals).to all(satisfy { _1.splines.splines.any? })
  end

  it "renders spline samples" do
    skip "conformance corpus is unavailable" unless File.file?(path)

    parsed = JXL::Codestream::Reader.new(File.binread(path)).read_all_headers.first
    image = JXL::VarDCT::Decoder.decode(parsed)

    expect(image.channels.map { _1[108, 19] }).to contain_exactly(
      be_within(0.000_01).of(0.948_496),
      be_within(0.000_01).of(0.493_538),
      be_within(0.000_01).of(0.513_754)
    )
  end
end
