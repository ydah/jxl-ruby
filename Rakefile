# frozen_string_literal: true

require "bundler/gem_tasks"
require "rspec/core/rake_task"
require "rubocop/rake_task"

RSpec::Core::RakeTask.new(:spec)
RuboCop::RakeTask.new

task default: %i[spec rubocop]

namespace :conformance do
  desc "Print the JPEG XL conformance progress table"
  task :report do
    ruby "tools/conformance_report.rb"
  end
end

namespace :fuzz do
  %i[truncate bitflip box].each do |mode|
    desc "Run the #{mode} decoder fuzzer"
    task mode do
      ruby "tools/fuzz.rb", mode.to_s
    end
  end
end

desc "Benchmark the configured JPEG XL corpus"
task :bench do
  ruby "tools/bench.rb"
end
