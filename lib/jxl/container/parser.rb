# frozen_string_literal: true

module JXL
  module Container
    class Parser
      attr_reader :codestream, :metadata, :level

      def initialize(data, ignore_brob: false)
        @data = data.b
        @metadata = {}
        @level = 5
        @boxes = []
        parse(ignore_brob)
      end

      def each_box(&block)
        return @boxes.each unless block

        @boxes.each(&block)
      end

      private

      def parse(ignore_brob)
        case Signature.detect(@data)
        when :codestream then @codestream = @data
        when :container then parse_container(ignore_brob)
        else raise SignatureError, "not a JPEG XL stream"
        end
      end

      def parse_container(ignore_brob)
        offset = 0
        while offset < @data.bytesize
          box, offset = read_box(offset)
          @boxes << box
        end
        validate_signature_box
        collect_contents(ignore_brob)
      end

      def read_box(offset)
        ensure_available(offset, 8)
        size32, type = @data.byteslice(offset, 8).unpack("Na4")
        header_size = 8
        size = size32
        if size32 == 1
          ensure_available(offset, 16)
          size = @data.unpack1("Q>", offset: offset + 8)
          header_size = 16
        elsif size32.zero?
          size = @data.bytesize - offset
        end

        uuid = nil
        if type == "uuid"
          ensure_available(offset, header_size + 16)
          uuid = @data.byteslice(offset + header_size, 16)
          header_size += 16
        end
        raise CorruptError, "box size smaller than header" if size < header_size

        ensure_available(offset, size)
        payload = @data.byteslice(offset + header_size, size - header_size)
        [Box.new(type:, payload:, size:, offset:, uuid:), offset + size]
      end

      def ensure_available(offset, length)
        return if offset >= 0 && length >= 0 && offset + length <= @data.bytesize

        raise TruncatedError, "truncated JPEG XL box"
      end

      def validate_signature_box
        first = @boxes.first
        return if first&.type == "JXL " && first.size == 12 && first.payload == "\r\n\x87\n".b

        raise SignatureError, "invalid JPEG XL container signature"
      end

      def collect_contents(ignore_brob)
        chunks = []
        chunk_kind = nil
        expected_part = 0
        final_part_seen = false

        @boxes.drop(1).each do |box|
          case box.type
          when "ftyp" then validate_file_type(box)
          when "jxll" then read_level(box)
          when "jxlc"
            raise CorruptError, "mixed jxlc and jxlp boxes" if chunk_kind == :parts
            raise CorruptError, "multiple jxlc boxes" unless chunks.empty?

            chunk_kind = :single
            chunks << box.payload
          when "jxlp"
            raise CorruptError, "mixed jxlc and jxlp boxes" if chunk_kind == :single
            raise CorruptError, "jxlp after final part" if final_part_seen

            chunk_kind = :parts
            index = box.payload&.unpack1("N") || raise(TruncatedError, "missing jxlp index")
            final_part_seen = !index.nobits?(0x8000_0000)
            raise CorruptError, "out-of-order jxlp box" unless (index & 0x7FFF_FFFF) == expected_part

            expected_part += 1
            chunks << box.payload.byteslice(4..)
          when "Exif" then @metadata[:exif] = box.payload
          when "xml " then @metadata[:xmp] = box.payload
          when "jumb" then @metadata[:jumbf] = box.payload
          when "jbrd" then @metadata[:jpeg_reconstruction] = box.payload
          when "brob"
            raise UnsupportedFeatureError, "Brotli-compressed box" unless ignore_brob
          end
        end
        raise CorruptError, "missing final jxlp box" if chunk_kind == :parts && !final_part_seen
        raise CorruptError, "missing JPEG XL codestream box" if chunks.empty?

        @codestream = chunks.join.b
      end

      def validate_file_type(box)
        raise CorruptError, "invalid JPEG XL file type box" unless box.payload&.start_with?("jxl \x00\x00\x00\x00".b)
      end

      def read_level(box)
        valid = box.payload&.bytesize == 1 && [5, 10].include?(box.payload.getbyte(0))
        raise CorruptError, "invalid jxll box" unless valid

        @level = box.payload.getbyte(0)
      end
    end
  end
end
