import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/diagnostics/scrub.dart';

void main() {
  group('scrubDiagnostic', () {
    test('removes file paths and file URIs', () {
      final text = scrubDiagnostic(
        'open failed /storage/emulated/0/DCIM/Camera/IMG_PRIVATE.jpg and file:///data/user/0/org.sauvbusard.app/cache/x.png',
      );
      expect(text, isNot(contains('PRIVATE')));
      expect(text, isNot(contains('/data/')));
      expect(text, contains('<chemin>'));
    });

    test('removes e-mail addresses, tokens, identifiers and coordinates', () {
      final text = scrubDiagnostic(
        'user alice@example.test token eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0In0.c2lnbmF0dXJl '
        'opaque abcdEFGH1234ijklMNOP5678qrst id 018f0000-0000-7000-8000-0000000000ad '
        'at 48.692054, 6.184417',
      );
      expect(text, isNot(contains('alice')));
      expect(text, isNot(contains('eyJ')));
      expect(text, isNot(contains('abcdEFGH')));
      expect(text, isNot(contains('018f0000')));
      expect(text, isNot(contains('48.692054')));
      expect(text, isNot(contains('6.184417')));
    });

    test('keeps technical context that helps diagnosis', () {
      const input = 'ArgumentError fmt=heic size=4194304 4000x3000 code 3 decoder=ImageDecoder';
      expect(scrubDiagnostic(input), input);
      expect(scrubDiagnostic('InvalidArgumentException_ReallyLongTypeNameWithoutDigits'), contains('ReallyLong'));
    });

    test('collapses whitespace and truncates', () {
      expect(scrubDiagnostic('a\n  b\t c'), 'a b c');
      final long = scrubDiagnostic('x' * 500, maxLength: 50);
      expect(long.length, 51);
      expect(long, endsWith('…'));
    });
  });

  group('stackExcerpt', () {
    test('keeps package frames only, with line numbers and no absolute path', () {
      final stack = StackTrace.fromString('''
#0      busardJpegliMalloc (package:busard_media/src/jpeg/jpegli_ffi.dart)
#1      encodeSync (package:busard_media/src/jpeg/jpeg_encoder_native.dart:25:11)
#2      main (file:///home/ci/work/app/lib/main.dart:3:1)
#3      run (package:sauvbusard/core/x.dart:7:3)
''');
      expect(
        stackExcerpt(stack),
        'package:busard_media.src.jpeg.jpegli_ffi.dart < package:busard_media.src.jpeg.jpeg_encoder_native.dart:25 < package:sauvbusard.core.x.dart:7',
      );
      expect(stackExcerpt(stack), isNot(contains('/')));
      expect(stackExcerpt(null), '');
    });
  });

  test('errorTypeName strips generics and punctuation', () {
    expect(errorTypeName(ArgumentError('x')), 'ArgumentError');
    expect(errorTypeName(<int>[1].map((e) => e)), isNot(contains('<')));
  });
}
