import 'dart:convert';
import 'dart:math';
import 'package:cryptography/cryptography.dart';

final _algorithm = Argon2id(parallelism: 1, memory: 19456, iterations: 2, hashLength: 32);

String newSalt() {
  final random = Random.secure();
  return base64Encode(List.generate(16, (_) => random.nextInt(256)));
}

Future<String> hashPassword(String password, String salt) async {
  final key = await _algorithm.deriveKeyFromPassword(password: password, nonce: base64Decode(salt));
  return base64Encode(await key.extractBytes());
}
