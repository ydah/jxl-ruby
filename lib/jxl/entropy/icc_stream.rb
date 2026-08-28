# frozen_string_literal: true

module JXL
  module Entropy
    module ICCStream # rubocop:disable Metrics/ModuleLength
      HEADER_SIZE = 128
      TAGS = %w[cprt wtpt bkpt rXYZ gXYZ bXYZ kXYZ rTRC gTRC bTRC kTRC chad desc chrm dmnd dmdd lumi].freeze
      TYPES = ["XYZ ", "desc", "text", "mluc", "para", "curv", "sf32", "gbd "].freeze
      INITIAL_HEADER = [
        0, 0, 0, 0, 0, 0, 0, 0, 4, 0, 0, 0, 109, 110, 116, 114,
        82, 71, 66, 32, 88, 89, 90, 32, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 97, 99, 115, 112, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 246, 214, 0, 1, 0, 0, 0, 0, 211, 45,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
      ].freeze

      module_function

      def read(reader, max_size: 64 * 1024 * 1024)
        size = Bit::Field.u64(reader)
        raise ResourceLimitError, "compressed ICC profile is too large" if size > max_size

        decoder = Decoder.read(reader, 41)
        bytes = []
        size.times do |index|
          previous = index.positive? ? bytes[index - 1] : 0
          previous2 = index > 1 ? bytes[index - 2] : 0
          value = decoder.read_uint(context(index, previous, previous2))
          raise CorruptError, "ICC byte is out of range" unless value.between?(0, 255)

          bytes << value
        end
        decoder.final_state!
        unpredict(bytes, max_size:).pack("C*")
      end

      def unpredict(encoded, max_size: 64 * 1024 * 1024) # rubocop:disable Metrics/AbcSize,Metrics/CyclomaticComplexity,Metrics/MethodLength,Metrics/PerceivedComplexity
        position = 0
        output_size, position = varint(encoded, position)
        command_size, position = varint(encoded, position)
        raise ResourceLimitError, "decoded ICC profile is too large" if output_size > max_size
        raise CorruptError, "ICC command stream is truncated" if position + command_size > encoded.length

        command_position = position
        commands_end = position + command_size
        position = commands_end
        output = []
        header = initial_header(output_size)
        HEADER_SIZE.times do |index|
          break if output.length == output_size

          predict_header!(output, header, index)
          output << ((take(encoded, position) + header[index]) & 255)
          position += 1
        end
        if output.length == output_size
          return finish(output, output_size, position, encoded.length, command_position, commands_end)
        end

        tag_count, command_position = varint(encoded, command_position, commands_end)
        if tag_count.positive?
          tag_count -= 1
          append_u32(output, tag_count)
          previous_start = HEADER_SIZE + (tag_count * 12)
          previous_size = 0
          while command_position < commands_end
            command = encoded[command_position]
            command_position += 1
            tag_code = command & 63
            break if tag_code.zero?

            tag, position = decode_tag(encoded, position, tag_code)
            output.concat(tag.bytes)
            tag_size = xyz_tag?(tag) ? 20 : previous_size
            if command.anybits?(64)
              tag_start, command_position = varint(encoded, command_position, commands_end)
            else
              tag_start = previous_start + previous_size
            end
            append_u32(output, tag_start)
            tag_size, command_position = varint(encoded, command_position, commands_end) if command.anybits?(128)
            append_u32(output, tag_size)
            previous_start = tag_start
            previous_size = tag_size
            append_companion_tags(output, tag_code, tag_start, tag_size)
            raise CorruptError, "decoded ICC profile exceeds its size" if output.length > output_size
          end
        end

        while command_position < commands_end
          command = encoded[command_position]
          command_position += 1
          case command
          when 1, 2, 3
            count, command_position = varint(encoded, command_position, commands_end)
            bytes = take_bytes(encoded, position, count)
            bytes = shuffle(bytes, command) unless command == 1
            output.concat(bytes)
            position += count
          when 4
            flags = take(encoded, command_position)
            command_position += 1
            width = (flags & 3) + 1
            order = (flags & 12) >> 2
            raise CorruptError, "invalid ICC predictor" if width == 3 || order == 3

            stride = width
            stride, command_position = varint(encoded, command_position, commands_end) if flags.anybits?(16)
            if stride < width || output.empty? || ((output.length - 1) >> 2) < stride
              raise CorruptError, "invalid ICC predictor stride"
            end

            count, command_position = varint(encoded, command_position, commands_end)
            residuals = take_bytes(encoded, position, count)
            residuals = shuffle(residuals, width) if width > 1
            start = output.length
            residuals.each_with_index do |residual, index|
              output << ((linear_prediction(output, start, index, stride, width, order) + residual) & 255)
            end
            position += count
          when 10
            output.concat("XYZ \0\0\0\0".bytes)
            output.concat(take_bytes(encoded, position, 12))
            position += 12
          when 16...(16 + TYPES.length)
            output.concat(TYPES.fetch(command - 16).bytes).push(0, 0, 0, 0)
          else
            raise CorruptError, "unknown ICC command"
          end
          raise CorruptError, "decoded ICC profile exceeds its size" if output.length > output_size
        end
        finish(output, output_size, position, encoded.length, command_position, commands_end)
      end

      def varint(bytes, position, limit = bytes.length)
        value = 0
        10.times do |index|
          byte = take(bytes, position, limit)
          position += 1
          raise CorruptError, "ICC varint overflows" if index == 9 && byte.anybits?(126)

          value |= (byte & 127) << (7 * index)
          return [value, position] if byte.nobits?(128)
        end
        raise CorruptError, "ICC varint is too long"
      end
      private_class_method :varint

      def take(bytes, position, limit = bytes.length)
        raise CorruptError, "ICC stream is truncated" if position >= limit

        bytes[position]
      end
      private_class_method :take

      def take_bytes(bytes, position, count)
        raise CorruptError, "ICC stream is truncated" if count.negative? || position + count > bytes.length

        bytes.slice(position, count)
      end
      private_class_method :take_bytes

      def finish(output, output_size, position, size, command_position, commands_end) # rubocop:disable Metrics/ParameterLists
        unless output.length == output_size && position == size && command_position == commands_end
          raise CorruptError, "invalid ICC stream ending"
        end

        output
      end
      private_class_method :finish

      def initial_header(size)
        INITIAL_HEADER.dup.tap { _1[0, 4] = [size].pack("N").bytes }
      end
      private_class_method :initial_header

      def predict_header!(output, header, position) # rubocop:disable Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity
        header[80, 4] = output[4, 4] if position == 8
        if position == 41
          header[41, 3] = "PPL".bytes if output[40] == "A".ord
          header[41, 3] = "SFT".bytes if output[40] == "M".ord
        elsif position == 42
          header[42, 2] = "I ".bytes if output[40, 2] == "SG".bytes
          header[42, 2] = "NW".bytes if output[40, 2] == "SU".bytes
        end
      end
      private_class_method :predict_header!

      def decode_tag(encoded, position, code)
        return ["rTRC", position] if code == 2
        return ["rXYZ", position] if code == 3
        return [TAGS.fetch(code - 4), position] unless code == 1

        [take_bytes(encoded, position, 4).pack("C*"), position + 4]
      rescue IndexError
        raise CorruptError, "unknown ICC tag"
      end
      private_class_method :decode_tag

      def xyz_tag?(tag) = %w[rXYZ gXYZ bXYZ kXYZ wtpt bkpt lumi].include?(tag)
      private_class_method :xyz_tag?

      def append_u32(output, value)
        raise CorruptError, "ICC value exceeds 32 bits" unless value.between?(0, 0xFFFF_FFFF)

        output.concat([value].pack("N").bytes)
      end
      private_class_method :append_u32

      def append_companion_tags(output, code, start, size)
        if code == 2
          %w[gTRC bTRC].each do |tag|
            output.concat(tag.bytes)
            append_u32(output, start)
            append_u32(output, size)
          end
        elsif code == 3
          %w[gXYZ bXYZ].each_with_index do |tag, index|
            output.concat(tag.bytes)
            append_u32(output, start + (size * (index + 1)))
            append_u32(output, size)
          end
        end
      end
      private_class_method :append_companion_tags

      def shuffle(data, width)
        height = Num.ceil_div(data.length, width)
        source = 0
        row = 0
        Array.new(data.length) do
          value = data[source]
          source += height
          source = (row += 1) if source >= data.length
          value
        end
      end
      private_class_method :shuffle

      def linear_prediction(data, start, index, stride, width, order) # rubocop:disable Metrics/AbcSize,Metrics/ParameterLists
        position = start + index
        values = 3.times.map do |offset|
          base = if width == 1
                   position - (stride * (offset + 1))
                 else
                   start + (index - (index % width)) - (stride * (offset + 1))
                 end
          data.slice(base, width).inject(0) { |value, byte| (value << 8) | byte }
        end
        predicted = case order
                    when 0 then values[0]
                    when 1 then (2 * values[0]) - values[1]
                    when 2 then (3 * values[0]) - (3 * values[1]) + values[2]
                    end
        shift = width - 1 - (index % width)
        (predicted >> (shift * 8)) & 255
      end
      private_class_method :linear_prediction

      def context(index, previous, previous2)
        return 0 if index <= 128

        1 + byte_kind1(previous) + (byte_kind2(previous2) * 8)
      end

      def byte_kind1(byte) # rubocop:disable Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity
        return 0 if byte.between?("a".ord, "z".ord) || byte.between?("A".ord, "Z".ord)
        return 1 if byte.between?("0".ord, "9".ord) || [".".ord, ",".ord].include?(byte)
        return 2 if byte.zero?
        return 3 if byte == 1
        return 4 if byte < 16
        return 6 if byte == 255
        return 5 if byte > 240

        7
      end
      private_class_method :byte_kind1

      def byte_kind2(byte)
        return 0 if byte.between?("a".ord, "z".ord) || byte.between?("A".ord, "Z".ord)
        return 1 if byte.between?("0".ord, "9".ord) || [".".ord, ",".ord].include?(byte)
        return 2 if byte < 16
        return 3 if byte > 240

        4
      end
      private_class_method :byte_kind2
    end
  end
end
