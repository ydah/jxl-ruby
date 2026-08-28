# frozen_string_literal: true

module JXL
  Event = Data.define(:type, :basic_info, :frame, :image) do
    def width = basic_info&.width || image&.width
    def height = basic_info&.height || image&.height
  end

  class Decoder
    EVENTS = %i[basic_info color_encoding frame full_image].freeze

    def initialize(**options)
      @options = options
      @buffer = +"".b
      @events = []
      @subscriptions = EVENTS
      @finished = false
      @decoded = false
    end

    # Selects which decoder events are queued.
    def subscribe(*events)
      unknown = events - EVENTS
      raise ArgumentError, "unknown decoder event: #{unknown.first}" unless unknown.empty?

      @subscriptions = events
      self
    end

    # Appends compressed input and emits any available metadata events.
    def feed(bytes)
      raise IOError, "decoder is finished" if @finished
      raise ArgumentError, "input must be a String" unless bytes.is_a?(String)

      @buffer << bytes.b
      limit = @options.fetch(:max_memory, 2 << 30)
      raise ResourceLimitError, "compressed input exceeds memory limit" if limit && @buffer.bytesize > limit

      read_basic_info
      read_image
      self
    end

    # Marks input complete and emits frame and full-image events.
    def finish
      @finished = true
      return self if @decoded

      read_basic_info(force: true)
      read_image(force: true)
      self
    end

    # Returns and removes the next subscribed event.
    def next_event = @events.shift

    private

    def read_basic_info(force: false)
      return if @basic_info

      @basic_info = BasicInfo.read(@buffer, max_pixels: @options.fetch(:max_pixels, 100_000_000))
      push(Event.new(type: :basic_info, basic_info: @basic_info, frame: nil, image: nil))
      push(Event.new(type: :color_encoding, basic_info: @basic_info, frame: nil, image: nil))
    rescue FormatError
      raise if force
    end

    def read_image(force: false)
      return unless @basic_info
      return if @decoded

      image = JXL.decode(@buffer, **@options)
      image.frames.each { |frame| push(Event.new(type: :frame, basic_info: @basic_info, frame:, image: nil)) }
      push(Event.new(type: :full_image, basic_info: @basic_info, frame: nil, image:))
      @decoded = true
    rescue FormatError
      raise if force
    end

    def push(event)
      @events << event if @subscriptions.include?(event.type)
    end
  end
end
