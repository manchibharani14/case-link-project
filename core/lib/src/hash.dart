import 'dart:convert';

import 'package:crypto/crypto.dart';

/// SHA-256 of the UTF-8 bytes of [text], as lower-case hex.
String sha256Hex(String text) {
  return sha256.convert(utf8.encode(text)).toString();
}

/// Short display form of a hash, e.g. `3f9a1c2d…`.
String shortHash(String hash, {int length = 12}) {
  if (hash.length <= length) return hash;
  return '${hash.substring(0, length)}…';
}
