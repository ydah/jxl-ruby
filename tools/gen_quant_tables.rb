# frozen_string_literal: true

require "zlib"

source, target = ARGV
abort "usage: ruby tools/gen_quant_tables.rb DUMP TARGET" unless source && target

bytes = File.binread(source)
abort "quantization dump must contain matching matrix and inverse-matrix halves" unless (bytes.bytesize % 8).zero?

File.binwrite(target, Zlib::Deflate.deflate(bytes.byteslice(0, bytes.bytesize / 2), Zlib::BEST_COMPRESSION))
