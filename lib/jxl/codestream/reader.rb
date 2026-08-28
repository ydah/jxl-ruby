# frozen_string_literal: true

module JXL
  module Codestream
    ParsedHeaders = Data.define(:basic_info, :transform_data, :frame_header, :toc, :sections)

    class Reader
      def initialize(data, max_pixels: 100_000_000)
        @container = Container::Parser.new(data, ignore_brob: true)
        @stream = @container.codestream
        @max_pixels = max_pixels
      end

      def read_headers
        bits = Bit::Reader.new(@stream, 2)
        size = Headers::SizeHeader.read(bits, max_pixels: @max_pixels)
        metadata = Headers::ImageMetadata.read(bits, max_pixels: @max_pixels)
        basic = BasicInfo.new(width: size.width, height: size.height, metadata:, container: @container,
                              bits_consumed: bits.bits_read)
        transform_data = Headers::CustomTransform.read(bits, xyb_encoded: metadata.xyb_encoded)
        Entropy::ICCStream.read(bits) if metadata.colour_encoding.want_icc

        bits.zero_pad_to_byte

        frame = Headers::FrameHeader.read(bits, metadata:, image_width: size.width, image_height: size.height)
        toc = Frame::TOC.read(bits, toc_entries(frame))
        sections = read_sections(2 + bits.byte_position, toc)
        ParsedHeaders.new(basic_info: basic, transform_data:, frame_header: frame, toc:, sections:)
      end

      private

      def read_sections(start, toc)
        raise TruncatedError, "frame sections are truncated" if start + toc.total_size > @stream.bytesize

        toc.offsets.zip(toc.sizes).map { |offset, length| @stream.byteslice(start + offset, length) }
      end

      def toc_entries(frame)
        group_dim = 128 << frame.group_size_shift
        width = Num.ceil_div(frame.width, frame.upsampling)
        height = Num.ceil_div(frame.height, frame.upsampling)
        groups = Num.ceil_div(width, group_dim) * Num.ceil_div(height, group_dim)
        dc_groups = Num.ceil_div(Num.ceil_div(width, 8), group_dim) * Num.ceil_div(Num.ceil_div(height, 8), group_dim)
        return 1 if groups == 1 && frame.passes.count.eql?(1)

        2 + dc_groups + (groups * frame.passes.count)
      end
    end
  end
end
