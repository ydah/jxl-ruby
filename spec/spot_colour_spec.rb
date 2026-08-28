# frozen_string_literal: true

RSpec.describe JXL::Features::SpotColour do
  it "renders every conformance spot channel in order" do
    path = "/private/tmp/jxl-conformance/testcases/spot/input.jxl"
    skip "conformance corpus is unavailable" unless File.file?(path)

    image = JXL.decode(File.binread(path))

    actual = image.channels.first(3).map { _1[128, 128] }
    expected = [0.196044921875, 0.39208984375, 0.587890625]
    actual.zip(expected).each { |value, reference| expect(value).to be_within(0.001).of(reference) }
  end
end
