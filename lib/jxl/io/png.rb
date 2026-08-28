# frozen_string_literal: true

require "zlib"

module JXL
  module IO
    module PNG
      SIGNATURE = "\x89PNG\r\n\x1A\n".b

      module_function

      def dump(image)
        header = [image.width, image.height, 8, 6, 0, 0, 0].pack("N2C5")
        rows = image.to_rgba8.bytes.each_slice(image.width * 4).map { "\0".b + _1.pack("C*") }.join
        SIGNATURE + chunk("IHDR", header) + chunk("iCCP", icc(image)) +
          chunk("IDAT", Zlib::Deflate.deflate(rows)) + chunk("IEND", "".b)
      end

      def chunk(type, data)
        body = type.b + data
        [data.bytesize].pack("N") + body + [Zlib.crc32(body)].pack("N")
      end
      private_class_method :chunk

      def icc(image)
        raise ArgumentError, "image has no ICC profile" unless image.icc_profile

        "jxl\0\0".b + Zlib::Deflate.deflate(image.icc_profile)
      end
      private_class_method :icc
    end
  end
end
