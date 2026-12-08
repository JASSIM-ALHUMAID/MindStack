// MindStack works fully offline (Phase 2: there is no network-error state).
// These checks fail if a change starts talking to the network.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Dart APIs and packages that open network connections.
final _networkApi = RegExp(
  r'''package:(http|dio|web_socket_channel|google_fonts|cached_network_image)/'''
  r'''|\bHttpClient\b|\bSocket\b|\bWebSocket\b|\bRawSocket\b'''
  r'''|\bNetworkImage\b|Image\.network\b|launchUrl\(\s*Uri\.parse\(\s*'https?:''',
);

void main() {
  // Libraries can still merge INTERNET into the built APK (ML Kit's Google
  // Play services dependencies do); this checks what the app itself asks for.
  test("the app's own Android manifest does not ask for internet access", () {
    // The debug and profile manifests add INTERNET for hot reload only.
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();

    expect(manifest, isNot(contains('android.permission.INTERNET')));
    expect(manifest, isNot(contains('ACCESS_NETWORK_STATE')));
  });

  test('no app code uses a network API', () {
    final offending = <String>[];
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'));
    for (final file in files) {
      final lines = file.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (_networkApi.hasMatch(lines[i])) {
          offending.add('${file.path}:${i + 1}: ${lines[i].trim()}');
        }
      }
    }

    expect(offending, isEmpty, reason: 'network code found');
  });

  test('pubspec has no direct network packages', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();

    for (final package in [
      'http',
      'dio',
      'web_socket_channel',
      'google_fonts',
      'cached_network_image',
    ]) {
      expect(
        RegExp('^  $package:', multiLine: true).hasMatch(pubspec),
        isFalse,
        reason: '$package opens network connections',
      );
    }
  });
}
