import 'dart:ffi';

@Native<
  Int32 Function(
    Pointer<Uint8>,
    Int32,
    Int32,
    Int32,
    Int32,
    Pointer<Pointer<Uint8>>,
    Pointer<Uint64>,
  )
>(symbol: 'busard_jpegli_encode', isLeaf: true)
external int busardJpegliEncode(
  Pointer<Uint8> rgba,
  int width,
  int height,
  int quality,
  int progressive,
  Pointer<Pointer<Uint8>> outData,
  Pointer<Uint64> outSize,
);

@Native<Pointer<Uint8> Function(Uint64)>(
  symbol: 'busard_jpegli_malloc',
  isLeaf: true,
)
external Pointer<Uint8> busardJpegliMalloc(int size);

@Native<Void Function(Pointer<Uint8>)>(
  symbol: 'busard_jpegli_free',
  isLeaf: true,
)
external void busardJpegliFree(Pointer<Uint8> data);
