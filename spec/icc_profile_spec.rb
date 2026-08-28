# frozen_string_literal: true

require "digest"

RSpec.describe JXL::Color::ICCProfile do
  profiles = {
    "alpha_triangles" => "87948cdb39dc5fe2044fa8a340b09b27ad06a3a0795f6eed5b8ef4cbcf6ea051",
    "bike" => "045567821c2b986ea4218c62d67068c26415cb5c7655fe7ae0f6c9ce0f5f6daf",
    "lz77_flower" => "c102d13c98a6a9f47c2cbf9d45f40350c2b9fd45009bb501537b95601f086f28",
    "grayscale_public_university" => "48d006762d583f6e354a3223c0a5aeaff7f45a324e229d237d69630bcc170241"
  }

  profiles.each do |name, digest|
    it "generates the #{name} output profile" do
      path = "/private/tmp/jxl-conformance/testcases/#{name}/input.jxl"
      skip "conformance corpus is unavailable" unless File.file?(path)

      encoding = JXL.info(File.binread(path), max_pixels: 1_000_000_000).metadata.colour_encoding

      expect(Digest::SHA256.hexdigest(described_class.create(encoding))).to eq(digest)
    end
  end

  it "generates sampled HDR transfer curves" do
    encoding = JXL::Headers::ColourEncoding.new(**JXL::Headers::ColourEncoding::DEFAULT)

    [16, 18].each do |transfer|
      profile = described_class.create(encoding.with(transfer_function: transfer))
      expect(profile).to include("curv".b)
      expect(profile.bytesize).to be > 8000
    end
  end
end
