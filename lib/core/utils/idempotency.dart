import 'dart:math';

final _random = Random.secure();

/// Random 128-bit key (32 hex chars) for the `Idempotency-Key` header.
String generateIdempotencyKey() {
  final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
  return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}
