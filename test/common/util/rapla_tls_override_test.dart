import 'dart:convert';
import 'dart:io';

import 'package:dualmate/common/util/rapla_tls_override.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

List<int> _decodePemDer(String pem) {
  final body = pem
      .split('\n')
      .map((line) => line.trim())
      .where(
        (line) =>
            line.isNotEmpty &&
            !line.startsWith('-----BEGIN ') &&
            !line.startsWith('-----END '),
      )
      .join();
  return base64Decode(body);
}

bool _containsAscii(List<int> bytes, String needle) {
  final target = ascii.encode(needle);
  outer:
  for (var i = 0; i <= bytes.length - target.length; i++) {
    for (var j = 0; j < target.length; j++) {
      if (bytes[i + j] != target[j]) continue outer;
    }
    return true;
  }
  return false;
}

void main() {
  test('bundles valid HARICA and Certum root certificates', () {
    final ders = RaplaHttpOverrides.bundledRootCaPems
        .map(_decodePemDer)
        .toList();

    expect(
      ders.any((der) => _containsAscii(der, 'HARICA TLS RSA Root CA 2021')),
      isTrue,
    );
    expect(
      ders.any((der) => _containsAscii(der, 'Certum Trusted Root CA')),
      isTrue,
    );

    final context = SecurityContext(withTrustedRoots: false);
    for (final pem in RaplaHttpOverrides.bundledRootCaPems) {
      expect(
        () => context.setTrustedCertificatesBytes(utf8.encode(pem)),
        returnsNormally,
      );
    }
  });

  test('createHttpClient loads bundled roots without errors', () {
    final logged = <String>[];
    final originalDebugPrint = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message != null) logged.add(message);
    };
    addTearDown(() => debugPrint = originalDebugPrint);

    final overrides = RaplaHttpOverrides();
    final emptyContextClient = overrides.createHttpClient(
      SecurityContext(withTrustedRoots: false),
    );
    final defaultContextClient = overrides.createHttpClient(null);
    addTearDown(() {
      emptyContextClient.close(force: true);
      defaultContextClient.close(force: true);
    });

    expect(logged, isEmpty);
  });
}
