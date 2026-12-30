import 'dart:math';

/// Core's client_id accepts [A-Za-z0-9_-]{16,64}. Generate 128 random bits
/// once per user submission, not once per HTTP attempt.
String newChatClientId() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256),
  ).map((value) => value.toRadixString(16).padLeft(2, '0')).join();
}
