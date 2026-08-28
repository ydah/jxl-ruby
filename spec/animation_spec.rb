# frozen_string_literal: true

RSpec.describe "animation decoding" do
  it "composites every Newton's cradle frame" do
    path = "/private/tmp/jxl-conformance/testcases/animation_newtons_cradle/input.jxl"
    skip "conformance corpus is unavailable" unless File.file?(path)

    image = JXL.decode(File.binread(path))

    expect([image.frames.length, image.frames.sum(&:duration)]).to eq([36, 82])
    expect(image.channels.map { _1[240, 180] }).to eq([150, 146, 146, 255].map { _1 / 255.0 })
  end

  it "omits non-visible reference frames" do
    path = "/tmp/jxl-conformance/testcases/blendmodes_5/input.jxl"
    skip "conformance corpus is unavailable" unless File.file?(path)

    expect(JXL.decode(File.binread(path)).frames.length).to eq(1)
  end
end
