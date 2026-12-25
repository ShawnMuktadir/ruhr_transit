import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ruhr_transit/core/network/extra_root_certificates.dart';

void main() {
  test('each extra root is one certificate that can be trusted', () {
    for (final pem in extraRootCertificates) {
      expect('BEGIN CERTIFICATE'.allMatches(pem), hasLength(1));
      SecurityContext().setTrustedCertificatesBytes(utf8.encode(pem));
    }
  });

  test('adds them on Android only', () {
    expect(
      trustExtraRootCertificates(
        context: SecurityContext(),
        platform: TargetPlatform.android,
      ),
      isTrue,
    );
    expect(
      trustExtraRootCertificates(
        context: SecurityContext(),
        platform: TargetPlatform.iOS,
      ),
      isFalse,
    );
  });
}
