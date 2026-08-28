# frozen_string_literal: true

module JXL
  class Encoder # rubocop:disable Metrics/ClassLength
    SIZE_DISTRIBUTION = Headers::SizeHeader::DIMENSION

    def initialize(image, bits_per_sample: 8)
      raise ArgumentError, "encoder requires RGB" unless image.channels.length >= 3
      raise ArgumentError, "unsupported bit depth" unless bits_per_sample.between?(1, 16)

      @image = image
      @bits_per_sample = bits_per_sample
    end

    def encode
      sections = frame_sections
      writer = Bit::Writer.new
      write_image_header(writer)
      writer.align
      write_frame_header(writer)
      writer.write(1, 0).align # TOC is not permuted
      sections.each { Bit::Field.write_u32(writer, _1.bytesize, *Frame::TOC_DISTRIBUTIONS) }
      writer.align
      Container::Signature::CODESTREAM + writer.bytes + sections.join
    end

    private

    def write_image_header(writer)
      write_size(writer)
      writer.write(1, 0) # custom metadata
      writer.write(1, 0) # no optional metadata
      writer.write(1, 0) # integer samples
      Bit::Field.write_u32(writer, @bits_per_sample, Bit::Field.val(8), Bit::Field.val(10),
                           Bit::Field.val(12), Bit::Field.bits_offset(6, 1))
      writer.write(1, 1) # 16-bit modular buffer
      Bit::Field.write_u32(writer, 0, Bit::Field.val(0), Bit::Field.val(1),
                           Bit::Field.bits_offset(4, 2), Bit::Field.bits_offset(12, 1))
      writer.write(1, 0) # RGB, not XYB
      writer.write(1, 1) # default sRGB colour encoding
      Bit::Field.write_u64(writer, 0) # metadata extensions
      writer.write(1, 1) # default transform data
    end

    def write_size(writer)
      writer.write(1, 0)
      Bit::Field.write_u32(writer, @image.height, *SIZE_DISTRIBUTION)
      writer.write(3, 0)
      Bit::Field.write_u32(writer, @image.width, *SIZE_DISTRIBUTION)
    end

    def write_frame_header(writer)
      writer.write(1, 0).write(2, 0).write(1, 1) # custom regular Modular frame
      Bit::Field.write_u64(writer, 0)
      writer.write(1, 0) # no colour transform
      Bit::Field.write_u32(writer, 1, *Headers::FRAME_UPSAMPLING_DISTRIBUTION)
      writer.write(2, 3) # 1024-pixel groups
      Bit::Field.write_u32(writer, 1, Bit::Field.val(1), Bit::Field.val(2),
                           Bit::Field.val(3), Bit::Field.bits_offset(3, 4))
      writer.write(1, 0) # full-size frame
      Bit::Field.write_u32(writer, 0, Bit::Field.val(0), Bit::Field.val(1),
                           Bit::Field.val(2), Bit::Field.bits_offset(2, 3))
      writer.write(1, 1) # last frame
      Bit::Field.write_u32(writer, 0, Bit::Field.val(0), Bit::Field.bits(4),
                           Bit::Field.bits_offset(5, 16), Bit::Field.bits_offset(10, 48))
      writer.write(1, 0).write(1, 0).write(2, 0) # no loop filters
      Bit::Field.write_u64(writer, 0) # loop-filter extensions
      Bit::Field.write_u64(writer, 0) # frame extensions
    end

    def frame_sections # rubocop:disable Metrics/AbcSize
      channels = transformed_channels
      return [single_group_section(channels)] if @image.width <= 1024 && @image.height <= 1024

      groups_x = Num.ceil_div(@image.width, 1024)
      groups_y = Num.ceil_div(@image.height, 1024)
      groups = Array.new(groups_x * groups_y) do |group|
        x = (group % groups_x) * 1024
        y = (group / groups_x) * 1024
        width = [1024, @image.width - x].min
        height = [1024, @image.height - y].min
        channels.flat_map { residuals(region(_1, x, y, width, height), width, height) }
      end
      packed = groups.flatten.map { Num.pack_signed(_1) }
      entropy = Entropy::Encoder.new(packed)
      global = global_section(entropy)
      dc_groups = Num.ceil_div(Num.ceil_div(@image.width, 8), 1024) *
                  Num.ceil_div(Num.ceil_div(@image.height, 8), 1024)
      group_sections = groups.map do |group|
        group_section(entropy, group.map { Num.pack_signed(_1) })
      end
      [global, *Array.new(dc_groups + 1, "".b), *group_sections]
    end

    def single_group_section(channels)
      packed = channels.flat_map { residuals(_1, @image.width, @image.height) }.map { Num.pack_signed(_1) }
      entropy = Entropy::Encoder.new(packed)
      writer = Bit::Writer.new
      writer.write(1, 1).write(1, 1) # default DC quantization and global MA tree
      write_tree(writer)
      entropy.write_header(writer)
      write_group_header(writer)
      entropy.write_symbols(writer)
      writer.bytes
    end

    def global_section(entropy)
      writer = Bit::Writer.new
      writer.write(1, 1).write(1, 1)
      write_tree(writer)
      entropy.write_header(writer)
      write_group_header(writer)
      writer.bytes
    end

    def group_section(entropy, values)
      writer = Bit::Writer.new
      writer.write(1, 1).write(1, 1)
      Bit::Field.write_u32(writer, 0, Bit::Field.val(0), Bit::Field.val(1),
                           Bit::Field.bits_offset(4, 2), Bit::Field.bits_offset(8, 18))
      entropy.write_symbols(writer, values)
      writer.bytes
    end

    def write_tree(writer)
      tree = Entropy::Encoder.new([0, 5, 0, 0, 0])
      tree.write(writer, context_count: 6)
    end

    def write_group_header(writer)
      writer.write(1, 1).write(1, 1) # global tree and default weighted header
      Bit::Field.write_u32(writer, 1, Bit::Field.val(0), Bit::Field.val(1),
                           Bit::Field.bits_offset(4, 2), Bit::Field.bits_offset(8, 18))
      Bit::Field.write_u32(writer, 0, *Array.new(4) { |value| Bit::Field.val(value) })
      Bit::Field.write_u32(writer, 0, Bit::Field.bits(3), Bit::Field.bits_offset(6, 8),
                           Bit::Field.bits_offset(10, 72), Bit::Field.bits_offset(13, 1096))
      Bit::Field.write_u32(writer, 6, Bit::Field.val(6), Bit::Field.bits(2),
                           Bit::Field.bits_offset(4, 2), Bit::Field.bits_offset(6, 10))
    end

    def transformed_channels # rubocop:disable Metrics/AbcSize
      maximum = (1 << @bits_per_sample) - 1
      source = @image.channels.first(3).map { |plane| plane.data.map { sample(_1, maximum) } }
      length = @image.width * @image.height
      Array.new(3) { Array.new(length) }.tap do |output|
        length.times do |index|
          red, green, blue = source.map { _1[index] }
          second = red - blue
          temporary = blue + (second >> 1)
          third = green - temporary
          output[0][index] = Num.i32(temporary + (third >> 1))
          output[1][index] = Num.i32(second)
          output[2][index] = Num.i32(third)
        end
      end
    end

    def sample(value, maximum)
      value = (value * maximum).round if value.is_a?(Float)
      raise ArgumentError, "sample is outside bit depth" unless value.between?(0, maximum)

      value
    end

    def region(values, x, y, width, height)
      height.times.flat_map { |row| values.slice(((y + row) * @image.width) + x, width) }
    end

    def residuals(values, width, height)
      plane = Plane.new(width, height)
      values.each_with_index.map do |value, index|
        x = index % width
        y = index / width
        residual = Num.i32(value - Modular::Predictor.predict(5, plane, x, y))
        plane[x, y] = value
        residual
      end
    end
  end
end
