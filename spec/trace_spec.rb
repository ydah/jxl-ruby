# frozen_string_literal: true

require "open3"
require "rbconfig"
require "tempfile"

RSpec.describe "trace comparison" do
  let(:tool) { File.expand_path("../tools/compare_trace.rb", __dir__) }

  it "reports the first mismatch with context" do
    Tempfile.create("reference") do |reference|
      Tempfile.create("actual") do |actual|
        reference.write("one\ntwo\nthree\n")
        actual.write("one\nwrong\nthree\n")
        reference.flush
        actual.flush

        _out, error, status = Open3.capture3(RbConfig.ruby, tool, reference.path, actual.path)
        expect(status.exitstatus).to eq(1)
        expect(error).to include("mismatch at line 2", "reference: two", "actual:    wrong")
      end
    end
  end
end
