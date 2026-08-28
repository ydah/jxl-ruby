# frozen_string_literal: true

RSpec.describe "image writers" do
  let(:metadata) { JXL::Headers::ImageMetadata.defaults.with(xyb_encoded: false) }
  let(:planes) { [0.0, 0.5, 1.0].map { JXL::Plane.new(1, 1, _1) } }
  let(:image) { JXL::Image.new(width: 1, height: 1, channels: planes, metadata:, icc_profile: "profile".b) }

  it "writes binary PPM and PAM pixels" do
    expect(JXL::IO::PPM.dump(image)).to eq("P6\n1 1\n255\n".b + [0, 128, 255].pack("C*"))
    expect(JXL::IO::PAM.dump(image)).to end_with([0, 128, 255, 255].pack("C*"))
  end

  it "writes little-endian PFM pixels" do
    header, body = JXL::IO::PFM.dump(image).split("-1.0\n", 2)

    expect(header).to eq("PF\n1 1\n")
    expect(body.unpack("e*")).to eq([0.0, 0.5, 1.0])
  end

  it "writes big-endian grayscale PGX pixels" do
    gray_metadata = metadata.with(colour_encoding: metadata.colour_encoding.with(colour_space: 1))
    gray = JXL::Image.new(width: 2, height: 1, channels: [JXL::Plane.new(2, 1).tap do |plane|
      plane.data.replace([0.0, 1.0])
    end], metadata: gray_metadata)

    expect(JXL::IO::PGX.dump(gray)).to eq("PG ML + 8 2 1\n".b + [0, 255].pack("C*"))
  end

  it "writes a PNG with the image profile" do
    png = JXL::IO::PNG.dump(image)
    offset = JXL::IO::PNG::SIGNATURE.bytesize
    chunks = {}
    while offset < png.bytesize
      length = png.unpack1("N", offset:)
      name = png.byteslice(offset + 4, 4)
      chunks[name] = png.byteslice(offset + 8, length)
      offset += length + 12
    end

    expect(chunks.keys).to eq(%w[IHDR iCCP IDAT IEND])
    expect(Zlib::Inflate.inflate(chunks.fetch("iCCP").byteslice(5..))).to eq("profile")
  end

  it "loads binary PPM and PNG pixels" do
    ppm = JXL::IO::PPM.dump(image)
    expected = image.channels.first(3).map { |plane| plane.data.map { |value| (value * 255).round / 255.0 } }
    expect(JXL::IO::PPM.load(ppm).channels.map(&:data)).to eq(expected)

    png = JXL::IO::PNG.dump(image)
    loaded = JXL::IO::PNG.load(png)
    expect(loaded.channels.map(&:data)).to eq(expected)
  end

  it "matches grayscale ICC profiles with grayscale PNG data" do
    gray_metadata = metadata.with(colour_encoding: metadata.colour_encoding.with(colour_space: 1))
    gray = image.with(channels: [planes.first], metadata: gray_metadata)
    png = JXL::IO::PNG.dump(gray.with(icc_profile: JXL::Color::ICCProfile.create(gray_metadata.colour_encoding)))

    expect(png.byteslice(24, 2).unpack("C2")).to eq([8, 0])
  end
end
