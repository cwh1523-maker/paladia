# PDFBox's JPEG-2000 decoder is optional. The app does not bundle that decoder,
# so R8 must not treat this reference as a missing release dependency.
-dontwarn com.gemalto.jp2.JP2Decoder
