# JPEG XL implementation map

| Area | Implementation |
|---|---|
| Container and boxes | `lib/jxl/container` |
| Headers and TOC | `lib/jxl/headers`, `lib/jxl/frame/toc.rb` |
| Prefix, ANS, HybridUint, LZ77 | `lib/jxl/entropy` |
| Modular and transforms | `lib/jxl/modular` |
| VarDCT and all transform strategies | `lib/jxl/vardct`, `lib/jxl/dct.rb` |
| Restoration and image features | `lib/jxl/filter`, `lib/jxl/features` |
| Colour and ICC | `lib/jxl/color` |
| Animation, blending, orientation | `lib/jxl/render`, `lib/jxl.rb` |
| Lossless encoder | `lib/jxl/encoder.rb`, `lib/jxl/entropy/encoder.rb` |
| Streaming API | `lib/jxl/decoder.rb` |

JPEG bitstream reconstruction from `jbrd` is outside the initial codec scope.
