# frozen_string_literal: true

RSpec.describe JXL::Decoder do
  let(:path) { "/private/tmp/jxl-conformance/testcases/alpha_triangles/input.jxl" }

  it "emits subscribed streaming events" do
    skip "conformance corpus is unavailable" unless File.file?(path)

    decoder = described_class.new.subscribe(:basic_info, :full_image)
    File.binread(path).bytes.each_slice(4096) { decoder.feed(_1.pack("C*")) }
    decoder.finish
    events = []
    loop do
      event = decoder.next_event
      break unless event

      events << event
    end

    expect(events.map(&:type)).to eq(%i[basic_info full_image])
    expect(events.first.width).to eq(1024)
    expect(events.last.image.height).to eq(1024)
  end

  it "enforces its compressed-input memory budget" do
    expect { described_class.new(max_memory: 2).feed("abc") }.to raise_error(JXL::ResourceLimitError)
  end
end
