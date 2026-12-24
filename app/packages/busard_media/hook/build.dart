import 'dart:io';
import 'dart:typed_data';

import 'package:code_assets/code_assets.dart';
import 'package:crypto/crypto.dart';
import 'package:hooks/hooks.dart';
import 'package:logging/logging.dart';
import 'package:native_toolchain_c/native_toolchain_c.dart';

typedef _Archive = ({String name, String repo, String commit, String sha256});

const _archives = <_Archive>[
  (
    name: 'jpegli',
    repo: 'google/jpegli',
    commit: 'c7d342c25d3587ac0110c915989ad94f414b6c8d',
    sha256: 'ba9ffab3d55b75c853c385b01ec1b1537845263267ca3094f3ecc8e86c5d0c32',
  ),
  (
    name: 'highway',
    repo: 'google/highway',
    commit: '271a9a0ed9de1232d9117f1572c3fe28f8542ec1',
    sha256: 'c42bcfe44d100223ea0043acb3da6de703103ca44bfb1d46b577c90939177f5f',
  ),
  (
    name: 'libjpeg-turbo',
    repo: 'libjpeg-turbo/libjpeg-turbo',
    commit: '8ecba3647edb6dd940463fedf38ca33a8e2a73d1',
    sha256: 'ed729127097af5000bfeddc6b3e679c4363bb1618ebfc07efb6b47f576471b4b',
  ),
];

const _jpegliSources = [
  'adaptive_quantization',
  'bit_writer',
  'bitstream',
  'color_transform',
  'common',
  'destination_manager',
  'downsample',
  'encode',
  'encode_finish',
  'encode_streaming',
  'entropy_coding',
  'error',
  'huffman',
  'input',
  'memory_manager',
  'quant',
  'simd',
];

const _highwaySources = [
  'abort',
  'aligned_allocator',
  'per_target',
  'print',
  'targets',
];

const _disabledHighwayTargets = [
  'HWY_AVX3',
  'HWY_AVX3_DL',
  'HWY_AVX3_SPR',
  'HWY_AVX3_ZEN4',
  'HWY_SSSE3',
  'HWY_SVE',
  'HWY_SVE2',
  'HWY_SVE_256',
  'HWY_SVE2_128',
  'HWY_NEON_BF16',
  'HWY_RVV',
];

void main(List<String> args) async {
  await build(args, (input, output) async {
    if (!input.config.buildCodeAssets) {
      return;
    }
    final logger = Logger('busard_media')
      ..onRecord
          .where((record) => record.level >= Level.WARNING)
          .listen((record) => stderr.writeln(record.message));
    final root = Directory.fromUri(
      input.outputDirectoryShared.resolve('sources/'),
    );
    final dirs = <String, String>{
      for (final archive in _archives)
        archive.name: await _fetch(archive, root, logger),
    };
    final headers = Directory('${root.path}/jpeglib-headers');
    if (!File('${headers.path}/.verified').existsSync()) {
      final staging = Directory('${headers.path}.$pid.tmp')..createSync();
      for (final name in ['jpeglib.h', 'jmorecfg.h']) {
        File('${dirs['libjpeg-turbo']}/$name')
            .copySync('${staging.path}/$name');
      }
      File('${staging.path}/.verified').writeAsStringSync('');
      _publish(staging, headers);
    }
    final targetOS = input.config.code.targetOS;
    final linkFlags = switch (targetOS) {
      OS.iOS || OS.macOS => ['-Wl,-dead_strip'],
      _ => ['-Wl,--gc-sections', '-Wl,--exclude-libs,ALL'],
    };
    final builder = CBuilder.library(
      name: 'busard_jpegli',
      assetName: 'src/jpeg/jpegli_ffi.dart',
      language: Language.cpp,
      std: 'c++17',
      cppLinkStdLib: targetOS == OS.android ? 'c++_static' : null,
      libraries: const ['m'],
      optimizationLevel: OptimizationLevel.o2,
      trackDependencies: false,
      sources: [
        'native/busard_jpegli.cc',
        for (final name in _jpegliSources)
          '${dirs['jpegli']}/lib/jpegli/$name.cc',
        for (final name in _highwaySources) '${dirs['highway']}/hwy/$name.cc',
      ],
      includes: ['native', dirs['jpegli']!, dirs['highway']!, headers.path],
      defines: {
        'HWY_DISABLED_TARGETS': '(${_disabledHighwayTargets.join('|')})',
      },
      flags: [
        '-fno-exceptions',
        '-fno-rtti',
        '-fvisibility=hidden',
        '-fvisibility-inlines-hidden',
        '-fmerge-all-constants',
        '-fno-builtin-fwrite',
        '-fno-builtin-fread',
        '-ffunction-sections',
        '-fdata-sections',
        '-w',
        ...linkFlags,
      ],
    );
    output.dependencies.addAll([
      input.packageRoot.resolve('native/busard_jpegli.cc'),
      input.packageRoot.resolve('native/jconfig.h'),
    ]);
    await builder.run(input: input, output: output, logger: logger);
  });
}

Future<String> _fetch(_Archive archive, Directory root, Logger logger) async {
  final dir = Directory('${root.path}/${archive.name}-${archive.commit}');
  if (File('${dir.path}/.verified').existsSync()) {
    return dir.path;
  }
  root.createSync(recursive: true);
  final url = Uri.parse(
    'https://codeload.github.com/${archive.repo}/tar.gz/${archive.commit}',
  );
  logger.warning('busard_media : téléchargement de $url');
  final client = HttpClient();
  final List<int> bytes;
  try {
    final response = await (await client.getUrl(url)).close();
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('HTTP ${response.statusCode}', uri: url);
    }
    bytes = await response
        .fold<BytesBuilder>(
          BytesBuilder(copy: false),
          (builder, chunk) => builder..add(chunk),
        )
        .then((builder) => builder.takeBytes());
  } finally {
    client.close();
  }
  final digest = sha256.convert(bytes).toString();
  if (digest != archive.sha256) {
    throw StateError(
      'busard_media: somme SHA-256 inattendue pour ${archive.repo}@'
      '${archive.commit} : $digest au lieu de ${archive.sha256}',
    );
  }
  final staging = Directory('${dir.path}.$pid.tmp')..createSync();
  final tarball = File('${staging.path}.tar.gz')..writeAsBytesSync(bytes);
  final result = await Process.run('tar', [
    'xzf',
    tarball.path,
    '-C',
    staging.path,
    '--strip-components=1',
  ]);
  tarball.deleteSync();
  if (result.exitCode != 0) {
    staging.deleteSync(recursive: true);
    throw ProcessException(
      'tar',
      const [],
      '${result.stderr}',
      result.exitCode,
    );
  }
  File('${staging.path}/.verified').writeAsStringSync(archive.sha256);
  _publish(staging, dir);
  return dir.path;
}

void _publish(Directory staging, Directory target) {
  if (target.existsSync() && !File('${target.path}/.verified').existsSync()) {
    target.deleteSync(recursive: true);
  }
  try {
    staging.renameSync(target.path);
  } on FileSystemException {
    if (!target.existsSync()) {
      rethrow;
    }
    staging.deleteSync(recursive: true);
  }
}
