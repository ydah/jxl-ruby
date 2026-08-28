# frozen_string_literal: true

module ImageAssertions
  def expect_image_close(expected, actual, max_abs: 1e-4)
    expect(actual.length).to eq(expected.length)
    differences = expected.zip(actual).map { |left, right| (left - right).abs }
    worst = differences.each_with_index.max
    return if worst.nil? || worst.first <= max_abs

    raise RSpec::Expectations::ExpectationNotMetError,
          "maximum absolute error #{worst.first} at index #{worst.last} exceeds #{max_abs}"
  end
end

RSpec.configure { |config| config.include ImageAssertions }
