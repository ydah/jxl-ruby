# frozen_string_literal: true

require "digest/md5"

module JXL
  module Color
    module ICCProfile # rubocop:disable Metrics/ModuleLength
      WHITE_POINTS = { 1 => [0.3127, 0.3290], 10 => [1.0 / 3, 1.0 / 3], 11 => [0.314, 0.351] }.freeze
      PRIMARIES = {
        1 => [[0.639998686, 0.330010138], [0.300003784, 0.600003357], [0.150002046, 0.059997204]],
        9 => [[0.708, 0.292], [0.170, 0.797], [0.131, 0.046]],
        11 => [[0.680, 0.320], [0.265, 0.690], [0.150, 0.060]]
      }.freeze
      BRADFORD = [[0.8951, 0.2664, -0.1614], [-0.7502, 1.7135, 0.0367],
                  [0.0389, -0.0685, 1.0296]].freeze
      BRADFORD_INVERSE = [[0.9869929, -0.1470543, 0.1599627], [0.4323053, 0.5183603, 0.0492912],
                          [-0.0085287, 0.0400428, 0.9684867]].freeze
      TRANSFER_NAMES = { 1 => "709", 8 => "Lin", 13 => "SRG", 16 => "PQ", 17 => "DCI", 18 => "HLG" }.freeze
      INTENT_NAMES = %w[Per Rel Sat Abs].freeze

      module_function

      def create(encoding)
        raise UnsupportedFeatureError, "ICC profile for embedded encoding" if encoding.want_icc
        unless [0, 1].include?(encoding.colour_space)
          raise UnsupportedFeatureError, "ICC profile colour space #{encoding.colour_space}"
        end

        white = encoding.white_point == 2 ? encoding.white_point_xy : WHITE_POINTS.fetch(encoding.white_point)
        primaries = if encoding.colour_space == 1
                      PRIMARIES[1]
                    elsif encoding.primaries == 2
                      encoding.primaries_xy
                    else
                      PRIMARIES.fetch(encoding.primaries)
                    end
        raise CorruptError, "missing custom ICC white point" unless white
        raise CorruptError, "missing custom ICC primaries" unless primaries

        header = create_header(encoding)
        table = +"\0\0\0\0".b
        tags = +"".b
        entries = []
        add_tag!(entries, tags, "desc", mluc(description(encoding)))
        add_tag!(entries, tags, "cprt", mluc("CC0"))
        white_xyz = encoding.colour_space == 1 ? xy_to_xyz(white) : [0.964203, 1.0, 0.824905]
        add_tag!(entries, tags, "wtpt", xyz_tag(white_xyz))
        if encoding.colour_space.zero?
          adaptation = adapt_to_d50(white)
          add_tag!(entries, tags, "chad", fixed_tag("sf32", adaptation.flatten))
          add_cicp!(entries, tags, encoding)
          rgb_matrix(primaries, white).transpose.each_with_index do |column, index|
            add_tag!(entries, tags, %w[rXYZ gXYZ bXYZ][index], xyz_tag(column))
          end
        end
        trc_offset = tags.bytesize
        trc = transfer_tag(encoding)
        tags << trc << ("\0" * ((-trc.bytesize) & 3))
        trc_names = encoding.colour_space == 1 ? ["kTRC"] : %w[rTRC gTRC bTRC]
        trc_names.each { entries << [_1, trc_offset, tags.bytesize - trc_offset] }

        table[0, 4] = [entries.length].pack("N")
        base = header.bytesize + 4 + (entries.length * 12)
        entries.each { |name, offset, size| table << name << [base + offset, size].pack("N2") }
        profile = header + table + tags
        profile[0, 4] = [profile.bytesize].pack("N")
        checksum = profile.dup
        checksum[44, 4] = checksum[64, 4] = "\0" * 4
        profile[84, 16] = Digest::MD5.digest(checksum)
        profile
      end

      def create_header(encoding)
        header = "\0" * 128
        header[4, 4] = "jxl "
        header[8, 4] = [0x04400000].pack("N")
        header[12, 4] = "mntr"
        header[16, 4] = encoding.colour_space == 1 ? "GRAY" : "RGB "
        header[20, 4] = "XYZ "
        header[24, 12] = [2019, 12, 1, 0, 0, 0].pack("n6")
        header[36, 8] = "acspAPPL"
        header[64, 4] = [encoding.rendering_intent].pack("N")
        header[68, 12] = [0x0000F6D6, 0x00010000, 0x0000D32D].pack("N3")
        header[80, 4] = "jxl "
        header
      end
      private_class_method :create_header

      def add_tag!(entries, tags, name, data)
        offset = tags.bytesize
        tags << data << ("\0" * ((-data.bytesize) & 3))
        entries << [name, offset, tags.bytesize - offset]
      end
      private_class_method :add_tag!

      def add_cicp!(entries, tags, encoding)
        return unless encoding.white_point == 1 && encoding.primaries != 2 && encoding.transfer_function

        primaries = encoding.primaries == 11 ? 12 : encoding.primaries
        add_tag!(entries, tags, "cicp", "cicp\0\0\0\0".b + [primaries, encoding.transfer_function, 0, 1].pack("C4"))
      end
      private_class_method :add_cicp!

      def mluc(text)
        "mluc".b + [0, 1, 12].pack("N3") + "enUS" + [text.bytesize * 2, 28].pack("N2") +
          text.bytes.flat_map { [0, _1] }.pack("C*")
      end
      private_class_method :mluc

      def xyz_tag(values) = fixed_tag("XYZ ", values)
      private_class_method :xyz_tag

      def fixed_tag(type, values)
        type.b + [0].pack("N") + values.map { fixed(_1) }.pack("N*")
      end
      private_class_method :fixed_tag

      def fixed(value)
        rounded = (Num.f32(value) * 65_536).round
        unless rounded.between?(-2_147_483_648, 2_147_483_647)
          raise CorruptError, "ICC fixed-point value is out of range"
        end

        Num.u32(rounded)
      end
      private_class_method :fixed

      def transfer_tag(encoding)
        return sampled_transfer_tag(encoding.transfer_function) if [16, 18].include?(encoding.transfer_function)

        params = if encoding.gamma
                   [1.0 / (encoding.gamma / 10_000_000.0)]
                 else
                   case encoding.transfer_function
                   when 13 then [2.4, 1.0 / 1.055, 0.055 / 1.055, 1.0 / 12.92, 0.04045]
                   when 1 then [1.0 / 0.45, 1.0 / 1.099, 0.099 / 1.099, 1.0 / 4.5, 0.081]
                   when 8 then [1.0, 1.0, 0.0, 1.0, 0.0]
                   when 17 then [2.6, 1.0, 0.0, 1.0, 0.0]
                   else raise UnsupportedFeatureError, "ICC transfer function #{encoding.transfer_function}"
                   end
                 end
        type = params.one? ? 0 : 3
        "para".b + [0, type, 0].pack("Nn2") + params.map { fixed(_1) }.pack("N*")
      end
      private_class_method :transfer_tag

      def sampled_transfer_tag(function)
        count = 4096
        values = Array.new(count) do |index|
          linear = Transfer.decode(index.fdiv(count - 1), function)
          (Num.clamp(linear, 0.0, 1.0) * 65_535).round
        end
        "curv".b + [0, count].pack("N2") + values.pack("n*")
      end
      private_class_method :sampled_transfer_tag

      def description(encoding)
        return "sRGB" if encoding.colour_space.zero? && encoding.white_point == 1 &&
                         encoding.primaries == 1 && encoding.transfer_function == 13

        space = encoding.colour_space == 1 ? "Gra" : "RGB"
        white = if encoding.white_point == 2
                  encoding.white_point_xy.join(";")
                else
                  { 1 => "D65", 10 => "EER", 11 => "DCI" }.fetch(encoding.white_point)
                end
        intent = INTENT_NAMES.fetch(encoding.rendering_intent)
        transfer = if encoding.gamma
                     "g#{encoding.gamma / 10_000_000.0}"
                   else
                     TRANSFER_NAMES.fetch(encoding.transfer_function)
                   end
        parts = [space, white]
        if encoding.colour_space.zero?
          primary = if encoding.primaries == 2
                      encoding.primaries_xy.flatten.join(";")
                    else
                      { 1 => "SRG", 9 => "202", 11 => "DCI" }.fetch(encoding.primaries)
                    end
          parts << primary
        end
        (parts + [intent, transfer]).join("_")
      end
      private_class_method :description

      def rgb_matrix(primaries, white)
        matrix = [primaries.map(&:first), primaries.map(&:last),
                  primaries.map { |x, y| 1.0 - x - y }]
        scales = multiply(inverse(matrix), xy_to_xyz(white))
        to_xyz = matrix.map { |row| row.each_with_index.map { |value, x| f32(value * scales[x]) } }
        multiply(adapt_to_d50(white), to_xyz)
      end
      private_class_method :rgb_matrix

      def adapt_to_d50(white)
        source = multiply(BRADFORD, xy_to_xyz(white))
        target = multiply(BRADFORD, [0.96422, 1.0, 0.82521])
        diagonal = Array.new(3) { |y| Array.new(3) { |x| x == y ? f32(target[y] / source[y]) : 0.0 } }
        multiply(BRADFORD_INVERSE, multiply(diagonal, BRADFORD))
      end
      private_class_method :adapt_to_d50

      def xy_to_xyz(point)
        x, y = point
        [f32(x / y), 1.0, f32((1.0 - x - y) / y)]
      end
      private_class_method :xy_to_xyz

      def multiply(a, b)
        unless b.first.is_a?(Array)
          return a.map do |row|
            f32(row.each_with_index.sum { |value, index| f32(value) * f32(b[index]) })
          end
        end

        Array.new(a.length) do |y|
          Array.new(b.first.length) do |x|
            f32(b.length.times.sum { |index| f32(a[y][index]) * f32(b[index][x]) })
          end
        end
      end
      private_class_method :multiply

      def inverse(matrix)
        a, b, c = matrix[0]
        d, e, f = matrix[1]
        g, h, i = matrix[2]
        determinant = (a * ((e * i) - (f * h))) - (b * ((d * i) - (f * g))) + (c * ((d * h) - (e * g)))
        raise CorruptError, "singular ICC primary matrix" if determinant.zero?

        [[(e * i) - (f * h), (c * h) - (b * i), (b * f) - (c * e)],
         [(f * g) - (d * i), (a * i) - (c * g), (c * d) - (a * f)],
         [(d * h) - (e * g), (b * g) - (a * h), (a * e) - (b * d)]].map do |row|
          row.map { f32(_1 / determinant) }
        end
      end
      private_class_method :inverse

      def f32(value) = Num.f32(value)
      private_class_method :f32
    end
  end
end
