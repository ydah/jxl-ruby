# frozen_string_literal: true

source, target = ARGV
abort "usage: ruby tools/gen_upsampling_weights.rb image_metadata.cc TARGET" unless source && target

text = File.read(source)
values = [2, 4, 8].flat_map do |factor|
  body = text[/kWeights#{factor}\[[0-9]+\] = \{(.*?)\};/m, 1] or abort "weights #{factor} not found"
  body.scan(/[-+]?(?:\d+\.\d*|\.\d+)(?:[eE][-+]?\d+)?/).map(&:to_f)
end
abort "expected 280 weights, got #{values.length}" unless values.length == 280

File.binwrite(target, values.pack("e*"))
