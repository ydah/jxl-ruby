# frozen_string_literal: true

require "open3"
require "tempfile"

RSpec.describe "conformance report" do
  it "summarizes official runner results and fails on a rejected case" do
    results = [
      { test_id: "passing", success: true,
        frame0_compare_npy: { actual_rmse: 1e-6, actual_peak_error: 2e-6 } },
      { test_id: "failing", success: false,
        frame0_compare_npy: { actual_rmse: 0.1, actual_peak_error: 0.2 } }
    ]
    Tempfile.create(["conformance", ".json"]) do |file|
      file.write(JSON.generate(results))
      file.flush
      output, status = Open3.capture2e({ "JXL_CONFORMANCE_RESULTS" => file.path },
                                       RbConfig.ruby, "tools/conformance_report.rb")
      expect(status).not_to be_success
      expect(output).to include("passing", "failing", "1/2")
    end
  end
end
