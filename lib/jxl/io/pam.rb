# frozen_string_literal: true

module JXL
  module IO
    module PAM
      module_function

      def dump(image)
        header = "P7\nWIDTH #{image.width}\nHEIGHT #{image.height}\nDEPTH 4\nMAXVAL 255\nTUPLTYPE RGB_ALPHA\nENDHDR\n"
        header.b + image.to_rgba8
      end
    end
  end
end
