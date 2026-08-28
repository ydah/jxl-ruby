# frozen_string_literal: true

require_relative "jxl/version"
require_relative "jxl/errors"
require_relative "jxl/num"
require_relative "jxl/plane"
require_relative "jxl/trace"
require_relative "jxl/io/npy"
require_relative "jxl/dct"
require_relative "jxl/container/signature"
require_relative "jxl/container/box"
require_relative "jxl/container/parser"
require_relative "jxl/bit/reader"
require_relative "jxl/bit/field"
require_relative "jxl/entropy/hybrid_uint"
require_relative "jxl/entropy/prefix_code"
require_relative "jxl/entropy/ans_distribution"
require_relative "jxl/entropy/decoder"
require_relative "jxl/entropy/icc_stream"
require_relative "jxl/entropy/permutation"
require_relative "jxl/vardct/ac_strategy"
require_relative "jxl/vardct/dequant"
require_relative "jxl/vardct/quantizer"
require_relative "jxl/vardct/block_context_map"
require_relative "jxl/vardct/chroma_from_luma"
require_relative "jxl/modular/ma_tree"
require_relative "jxl/modular/predictor"
require_relative "jxl/modular/weighted"
require_relative "jxl/modular/group_header"
require_relative "jxl/modular/transform"
require_relative "jxl/modular/decoder"
require_relative "jxl/modular/stream"
require_relative "jxl/vardct/lf_global"
require_relative "jxl/vardct/lf_group"
require_relative "jxl/vardct/coeff_order"
require_relative "jxl/vardct/hf_global"
require_relative "jxl/vardct/pass_group"
require_relative "jxl/vardct/reconstructor"
require_relative "jxl/color/opsin"
require_relative "jxl/color/transfer"
require_relative "jxl/filter/gaborish"
require_relative "jxl/filter/epf"
require_relative "jxl/features/upsampling"
require_relative "jxl/features/noise"
require_relative "jxl/vardct/decoder"
require_relative "jxl/headers/size_header"
require_relative "jxl/headers/bit_depth"
require_relative "jxl/headers/colour_encoding"
require_relative "jxl/headers/image_metadata"
require_relative "jxl/headers/custom_transform"
require_relative "jxl/headers/frame_header"
require_relative "jxl/frame/toc"
require_relative "jxl/basic_info"
require_relative "jxl/codestream/reader"

module JXL
  module_function

  def info(data, **) = BasicInfo.read(data, **)

  def decode(data, **)
    parsed = Codestream::Reader.new(data, **).read_headers
    return VarDCT::Decoder.decode(parsed) if parsed.frame_header.encoding == :vardct

    Modular::Decoder.decode(data, **)
  end
end
