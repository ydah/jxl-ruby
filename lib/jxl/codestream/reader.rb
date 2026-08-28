# frozen_string_literal: true

module JXL
  module Codestream
    ParsedHeaders = Data.define(:basic_info, :transform_data, :icc_profile, :frame_header, :toc, :sections)

    class Reader
      def initialize(data, max_pixels: 100_000_000)
        @container = Container::Parser.new(data, ignore_brob: true)
        @stream = @container.codestream
        @max_pixels = max_pixels
      end

      def read_headers
        read_all_headers.first
      end

      def read_all_headers
        bits = Bit::Reader.new(@stream, 2)
        size = Headers::SizeHeader.read(bits, max_pixels: @max_pixels)
        metadata = Headers::ImageMetadata.read(bits, max_pixels: @max_pixels)
        basic = BasicInfo.new(width: size.width, height: size.height, metadata:, container: @container,
                              bits_consumed: bits.bits_read)
        transform_data = Headers::CustomTransform.read(bits, xyb_encoded: metadata.xyb_encoded)
        icc_profile = Entropy::ICCStream.read(bits) if metadata.colour_encoding.want_icc

        bits.zero_pad_to_byte
        offset = 2 + bits.byte_position
        frames = []
        loop do
          raise TruncatedError, "missing frame header" if offset > @stream.bytesize

          frame_bits = Bit::Reader.new(@stream, offset)
          frame = Headers::FrameHeader.read(frame_bits, metadata:, image_width: size.width, image_height: size.height)
          toc = Frame::TOC.read(frame_bits, toc_entries(frame))
          section_start = offset + frame_bits.byte_position
          sections = read_sections(section_start, toc)
          frames << ParsedHeaders.new(basic_info: basic, transform_data:, icc_profile:, frame_header: frame,
                                      toc:, sections:)
          break if frame.last

          offset = section_start + toc.total_size
          raise TruncatedError, "missing final frame" if offset >= @stream.bytesize
        end
        frames
      end

      private

      def read_sections(start, toc)
        raise TruncatedError, "frame sections are truncated" if start + toc.total_size > @stream.bytesize

        toc.offsets.zip(toc.sizes).map { |offset, length| @stream.byteslice(start + offset, length) }
      end

      def toc_entries(frame)
        group_dim = 128 << frame.group_size_shift
        width = frame.encoded_width
        height = frame.encoded_height
        groups = Num.ceil_div(width, group_dim) * Num.ceil_div(height, group_dim)
        dc_groups = Num.ceil_div(frame.blocks_width, group_dim) * Num.ceil_div(frame.blocks_height, group_dim)
        return 1 if groups == 1 && frame.passes.count.eql?(1)

        2 + dc_groups + (groups * frame.passes.count)
      end
    end
  end
end
