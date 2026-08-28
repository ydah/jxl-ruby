# frozen_string_literal: true

RSpec.describe "JPEG XL conformance" do
  cases_file = ENV.fetch("JXL_CONFORMANCE_CASES", nil)
  cases_file = nil unless cases_file && File.file?(cases_file)
  cases = cases_file ? File.readlines(cases_file, chomp: true).reject(&:empty?) : []

  if cases.empty?
    it "has conformance data available" do
      skip "set JXL_CONFORMANCE_CASES to main_level5.txt"
    end
  else
    cases.each do |name|
      it name do
        directory = File.join(File.dirname(cases_file), name)
        reference = File.join(directory, "reference_image.npy")
        skip "reference_image.npy is unavailable" unless File.file?(reference)

        image = JXL.decode(File.binread(File.join(directory, "input.jxl")))
        shape, expected = JXL::IO::NPY.load(reference)
        actual = image.frames.flat_map { _1.planes.first(shape.last).map(&:data).transpose.flatten }
        expect(actual.length).to eq(expected.length)
        errors = expected.zip(actual).map { |wanted, got| wanted - got }
        metadata = JSON.parse(File.read(File.join(directory, "test.json")))
        limit = metadata.fetch("frames").map { _1.fetch("rms_error") }.max
        rms = Math.sqrt(errors.sum { _1 * _1 } / errors.length)
        expect(rms).to be <= limit
      end
    end
  end
end
