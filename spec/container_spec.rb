# frozen_string_literal: true

RSpec.describe JXL::Container::Parser do
  def box(type, payload, size: nil)
    [size || (payload.bytesize + 8), type].pack("Na4") + payload
  end

  let(:signature) { JXL::Container::Signature::CONTAINER }

  it "accepts a bare codestream" do
    bytes = "\xFF\x0Adata".b
    expect(described_class.new(bytes).codestream).to eq(bytes)
  end

  it "parses boxes and concatenates ordered jxlp payloads" do
    bytes = signature + box("ftyp", "jxl \x00\x00\x00\x00jxl ".b) +
            box("jxll", "\x0A".b) + box("jxlp", [0].pack("N") + "abc") +
            box("jxlp", [0x8000_0001].pack("N") + "def")
    parser = described_class.new(bytes)
    expect(parser.codestream).to eq("abcdef")
    expect(parser.level).to eq(10)
    expect(parser.each_box.map(&:type)).to eq(["JXL ", "ftyp", "jxll", "jxlp", "jxlp"])
  end

  it "supports extended-size and terminal-size boxes" do
    large = [1, "free", 19].pack("Na4Q>") + "abc"
    terminal = [0, "jxlc"].pack("Na4") + "\xFF\x0A".b
    parser = described_class.new(signature + large + terminal)
    expect(parser.codestream).to eq("\xFF\x0A".b)
  end

  it "rejects corrupt and truncated boxes" do
    expect { described_class.new("bad") }.to raise_error(JXL::SignatureError)
    expect { described_class.new(signature + [20, "jxlc"].pack("Na4")) }.to raise_error(JXL::TruncatedError)

    parts = signature + box("jxlp", [1].pack("N") + "data")
    expect { described_class.new(parts) }.to raise_error(JXL::CorruptError, /out-of-order/)
  end

  it "parses current conformance containers when available" do
    path = "/private/tmp/jxl-conformance/testcases/cafe/input.jxl"
    skip "conformance checkout unavailable" unless File.exist?(path)

    parser = described_class.new(File.binread(path))
    expect(parser.codestream).to start_with("\xFF\x0A".b)
    expect(parser.metadata[:jpeg_reconstruction]).not_to be_empty
  end
end
