# frozen_string_literal: true

module JXL
  class Frame
    attr_reader :planes, :duration, :timecode, :name, :blend_info

    def initialize(planes:, duration:, timecode:, name:, blend_info:)
      @planes = planes
      @duration = duration
      @timecode = timecode
      @name = name
      @blend_info = blend_info
    end
  end

  class Image
    attr_reader :width, :height, :channels, :metadata, :frames, :icc_profile

    def initialize(width:, height:, channels:, metadata:, frames: [], icc_profile: nil) # rubocop:disable Metrics/ParameterLists
      @width = width
      @height = height
      @channels = channels
      @metadata = metadata
      @frames = frames
      @icc_profile = icc_profile
    end

    def with(**changes)
      self.class.new(width: changes.fetch(:width, width), height: changes.fetch(:height, height),
                     channels: changes.fetch(:channels, channels), metadata: changes.fetch(:metadata, metadata),
                     frames: changes.fetch(:frames, frames), icc_profile: changes.fetch(:icc_profile, icc_profile))
    end

    def num_color_channels = channels.length - metadata.extra_channels.length
    def extra_channels = channels.drop(num_color_channels)
    def color_encoding = metadata.colour_encoding

    # Returns interleaved RGBA pixels with 8-bit unsigned samples.
    def to_rgba8 = interleaved_rgba.map { |value| (Num.clamp(value, 0.0, 1.0) * 255).round }.pack("C*")

    # Returns little-endian interleaved RGBA pixels with 16-bit unsigned samples.
    def to_rgba16
      interleaved_rgba.map { |value| (Num.clamp(value, 0.0, 1.0) * 65_535).round }.pack("v*")
    end

    # Returns little-endian interleaved RGBA pixels with binary32 samples.
    def to_float = interleaved_rgba.pack("e*")

    private

    def interleaved_rgba
      colour = num_color_channels == 1 ? [channels[0]] * 3 : channels.first(3)
      alpha_index = metadata.extra_channels.index { _1.type.zero? }
      alpha = extra_channels[alpha_index] if alpha_index
      [].tap do |values|
        (width * height).times do |pixel|
          colour.each { |plane| values << plane.data[pixel] }
          values << (alpha ? alpha.data[pixel] : 1.0)
        end
      end
    end
  end
end
