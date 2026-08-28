# frozen_string_literal: true

require "open3"
require "rbconfig"

RSpec.describe "jxlinfo executable" do
  it "prints basic information for a codestream" do
    path = "/private/tmp/jxl-conformance/testcases/alpha_triangles/input.jxl"
    skip "conformance checkout unavailable" unless File.exist?(path)

    executable = File.expand_path("../exe/jxlinfo", __dir__)
    output, error, status = Open3.capture3({ "RUBYLIB" => File.expand_path("../lib", __dir__) },
                                           RbConfig.ruby, executable, path)
    expect(status).to be_success
    expect(error).to be_empty
    expect(output).to include("JPEG XL image, 1024x1024", "9-bit RGB+Alpha", "Color space: RGB")
  end
end
