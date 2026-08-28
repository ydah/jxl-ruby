# frozen_string_literal: true

source, target = ARGV
abort "usage: ruby tools/gen_afv_basis.rb dec_transforms-inl.h TARGET" unless source && target

body = File.read(source)[/k4x4AFVBasis\[16\]\[16\] = \{(.*?)\n  \};/m, 1]
abort "AFV basis was not found" unless body

values = body.scan(/[-+]?(?:\d+\.\d*|\.\d+)(?:[eE][-+]?\d+)?/).map(&:to_f)
abort "expected 256 AFV basis values, got #{values.length}" unless values.length == 256

File.binwrite(target, values.pack("e*"))
