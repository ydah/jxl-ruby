# frozen_string_literal: true

RSpec.describe "JPEG XL conformance" do
  cases_file = ENV.fetch("JXL_CONFORMANCE_CASES", File.expand_path("../testcases/main_level5.txt", __dir__))
  cases = File.exist?(cases_file) ? File.readlines(cases_file, chomp: true).reject(&:empty?) : []

  if cases.empty?
    it "has conformance data available" do
      skip "set JXL_CONFORMANCE_CASES to a conformance main_level5.txt"
    end
  else
    cases.each do |name|
      it name do
        skip "decoder milestone not reached"
      end
    end
  end
end
