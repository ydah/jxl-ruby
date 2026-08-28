# frozen_string_literal: true

require_relative "lib/jxl/version"

Gem::Specification.new do |spec|
  spec.name = "jxl"
  spec.version = JXL::VERSION
  spec.authors = ["Yudai Yudai"]
  spec.email = ["t.yudai92@gmail.com"]

  spec.summary = "Pure Ruby JPEG XL codec"
  spec.description = "A JPEG XL decoder and encoder implemented in Ruby without native extensions."
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.2.0"
  spec.metadata["rubygems_mfa_required"] = "true"

  gemspec = File.basename(__FILE__)
  spec.files = IO.popen(%w[git ls-files -z], chdir: __dir__, err: IO::NULL) do |ls|
    ls.readlines("\x0", chomp: true).reject do |f|
      (f == gemspec) ||
        f.start_with?(*%w[bin/ Gemfile .gitignore .rspec spec/ .github/])
    end
  end
  spec.bindir = "exe"
  spec.executables = spec.files.grep(%r{\Aexe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]
end
