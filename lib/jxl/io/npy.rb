# frozen_string_literal: true

module JXL
  module IO
    module NPY
      MAGIC = "\x93NUMPY".b
      FORMATS = {
        "<f4" => "e*",
        "<f8" => "E*",
        "|u1" => "C*",
        "<u2" => "v*",
        "<i4" => "l<*"
      }.freeze

      module_function

      def load(path)
        data = File.binread(path)
        raise FormatError, "invalid NPY signature" unless data.start_with?(MAGIC)

        major = data.getbyte(6)
        header_offset, header_length = header_location(data, major)
        header = data.byteslice(header_offset, header_length)
        descriptor = header[/['"]descr['"]\s*:\s*['"]([^'"]+)['"]/, 1]
        fortran = header[/['"]fortran_order['"]\s*:\s*(True|False)/, 1]
        raise FormatError, "invalid NPY header" unless descriptor && fortran
        raise UnsupportedFeatureError, "Fortran-order NPY array" if fortran == "True"

        shape = parse_shape(header)
        format = FORMATS[descriptor] || raise(UnsupportedFeatureError, "NPY dtype #{descriptor}")
        values = data.byteslice((header_offset + header_length)..).unpack(format)
        expected = shape.inject(1, :*)
        unless values.length == expected
          raise CorruptError,
                "NPY shape contains #{expected} values, got #{values.length}"
        end

        [shape, values]
      end

      def dump(path, shape, values, descriptor: "<f4")
        format = FORMATS[descriptor] || raise(UnsupportedFeatureError, "NPY dtype #{descriptor}")
        expected = shape.inject(1, :*)
        raise ArgumentError, "shape does not match values" unless expected == values.length

        shape_text = shape.length == 1 ? "#{shape.first}," : shape.join(", ")
        dictionary = "{'descr': '#{descriptor}', 'fortran_order': False, 'shape': (#{shape_text}), }"
        padding = 16 - ((MAGIC.bytesize + 4 + dictionary.bytesize + 1) % 16)
        header = "#{dictionary}#{' ' * padding}\n"
        File.binwrite(path, MAGIC + [1, 0, header.bytesize].pack("CCv") + header + values.pack(format))
      end

      def dump_image(path, image)
        frame_planes = image.frames.empty? ? [image.channels] : image.frames.map(&:planes)
        channels = image.num_color_channels + image.metadata.extra_channels.length
        values = frame_planes.flat_map { |planes| planes.first(channels).map(&:data).transpose.flatten }
        dump(path, [frame_planes.length, image.height, image.width, channels], values)
      end

      def header_location(data, major)
        case major
        when 1 then [10, data.unpack1("v", offset: 8)]
        when 2, 3 then [12, data.unpack1("V", offset: 8)]
        else raise UnsupportedFeatureError, "NPY version #{major}"
        end
      end
      private_class_method :header_location

      def parse_shape(header)
        text = header[/['"]shape['"]\s*:\s*\(([^)]*)\)/, 1]
        raise FormatError, "invalid NPY shape" unless text

        text.split(",").filter_map do |part|
          next if part.strip.empty?

          Integer(part, 10)
        end
      end
      private_class_method :parse_shape
    end
  end
end
