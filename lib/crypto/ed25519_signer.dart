import 'dart:convert';
import 'package:cryptography/cryptography.dart' as crypto_ed;
import 'package:shared_preferences/shared_preferences.dart';
import 'audit_chain_service.dart';

typedef SigningPayload = Map<String, dynamic>;

class SealedEndorsementProof {
  final String payloadSha256;
  final String publicKeyHex;
  final String signatureB64;
  final String signedAtUtc;

  const SealedEndorsementProof({
    required this.payloadSha256,
    required this.publicKeyHex,
    required this.signatureB64,
    required this.signedAtUtc,
  });

  /// Short human-readable seal identifier for cards and PDF footers.
  String get shortSealId {
    final prefix = payloadSha256.length >= 12
        ? payloadSha256.substring(0, 12).toUpperCase()
        : payloadSha256.toUpperCase();
    return 'PD-$prefix';
  }
}

/// Pure-Dart Ed25519 (RFC 8032) signer & verifier for AC 120-78B endorsements.
class Ed25519Signer {
  static const String _seedPrefKey = 'pilot_diarium_ed25519_seed_b64';
  static final crypto_ed.Ed25519 _algorithm = crypto_ed.Ed25519();

  /// Loads or creates the device's persistent Ed25519 signing keypair.
  static Future<crypto_ed.SimpleKeyPair> getOrCreateDeviceKeyPair() async {
    final prefs = await SharedPreferences.getInstance();
    final savedB64 = prefs.getString(_seedPrefKey);

    if (savedB64 != null && savedB64.isNotEmpty) {
      final seedBytes = base64Decode(savedB64);
      if (seedBytes.length == 32) {
        return _algorithm.newKeyPairFromSeed(seedBytes);
      }
    }

    final generated = await _algorithm.newKeyPair();
    final seed = await generated.extractPrivateKeyBytes();
    await prefs.setString(_seedPrefKey, base64Encode(seed));
    return generated;
  }

  /// Signs a canonical endorsement payload with an explicit [keyPair]
  /// (pass a generated keyPair directly in unit tests without SharedPreferences).
  static Future<SealedEndorsementProof> signPayload(
    SigningPayload endorsementFields, {
    crypto_ed.SimpleKeyPair? keyPair,
    String? signedAtUtcOverride,
  }) async {
    final kp = keyPair ?? await getOrCreateDeviceKeyPair();
    final signedAt =
        signedAtUtcOverride ?? DateTime.now().toUtc().toIso8601String();

    final canonical = buildCanonicalEndorsement(
      endorsementFields,
      signedAtUtc: signedAt,
    );
    final payloadHash = AuditChainService.sha256Hex(canonical);
    final signature = await _algorithm.sign(
      utf8.encode(canonical),
      keyPair: kp,
    );
    final pubKey = await kp.extractPublicKey();

    return SealedEndorsementProof(
      payloadSha256: payloadHash,
      publicKeyHex: _bytesToHex(pubKey.bytes),
      signatureB64: base64Encode(signature.bytes),
      signedAtUtc: signedAt,
    );
  }

  /// Verifies that an endorsement's content still matches both its SHA-256
  /// fingerprint and its Ed25519 digital signature.
  static Future<bool> verifyEndorsement({
    required SigningPayload endorsementFields,
    required String signedAtUtc,
    required String expectedPayloadSha256,
    required String publicKeyHex,
    required String signatureB64,
  }) async {
    try {
      final canonical = buildCanonicalEndorsement(
        endorsementFields,
        signedAtUtc: signedAtUtc,
      );
      final recomputedHash = AuditChainService.sha256Hex(canonical);
      if (recomputedHash != expectedPayloadSha256) {
        return false;
      }

      final pubBytes = _hexToBytes(publicKeyHex);
      final sigBytes = base64Decode(signatureB64);
      if (pubBytes.length != 32 || sigBytes.length != 64) {
        return false;
      }

      final pubKey = crypto_ed.SimplePublicKey(
        pubBytes,
        type: crypto_ed.KeyPairType.ed25519,
      );
      final sig = crypto_ed.Signature(sigBytes, publicKey: pubKey);

      return await _algorithm.verify(
        utf8.encode(canonical),
        signature: sig,
      );
    } catch (_) {
      return false;
    }
  }

  /// Deterministic subset of legally material endorsement fields.
  static String buildCanonicalEndorsement(
    SigningPayload fields, {
    required String signedAtUtc,
  }) {
    final material = <String, dynamic>{
      'aircraft': (fields['aircraft'] ?? '').toString().trim(),
      'cfiNumber': (fields['cfiNumber'] ?? '').toString().trim(),
      'cfiReEndDate': (fields['cfiReEndDate'] ?? '').toString().trim(),
      'date': (fields['date'] ?? '').toString().trim(),
      'fullText': (fields['fullText'] ?? '').toString().trim(),
      'instructorName': (fields['instructorName'] ?? '').toString().trim(),
      'signedAtUtc': signedAtUtc,
      'studentCert': (fields['studentCert'] ?? '').toString().trim(),
      'studentName': (fields['studentName'] ?? '').toString().trim(),
      'typeTitle': (fields['typeTitle'] ?? '').toString().trim(),
    };
    return AuditChainService.canonicalStringify(material);
  }

  /// Compact QR payload embedded on exported endorsement PDFs.
  static String buildQrVerificationPayload(SigningPayload endorsement) {
    final hash = (endorsement['payloadSha256'] ?? '').toString();
    final pub = (endorsement['signerPublicKeyHex'] ?? '').toString();
    final sig = (endorsement['ed25519SignatureB64'] ?? '').toString();
    final signedAt = (endorsement['signedAtUtc'] ?? '').toString();

    return jsonEncode({
      'app': 'PilotsDiarium',
      'std': 'FAA-AC-120-78B',
      'type': endorsement['typeTitle'] ?? '',
      'date': endorsement['date'] ?? '',
      'cfi': endorsement['cfiNumber'] ?? '',
      'reed': endorsement['cfiReEndDate'] ?? '',
      'sha256': hash.length > 24 ? hash.substring(0, 24) : hash,
      'pub': pub.length > 24 ? pub.substring(0, 24) : pub,
      'sig': sig.length > 24 ? sig.substring(0, 24) : sig,
      'ts': signedAt,
    });
  }

  /// Validates FAA 89 FR 80020 CFI Recent Experience End Date (MM/YYYY).
  static bool isValidReEndDate(String raw) {
    final cleaned = raw.trim();
    final match = RegExp(r'^(0[1-9]|1[0-2])/(20\d{2})$').firstMatch(cleaned);
    return match != null;
  }

  static String _bytesToHex(List<int> bytes) {
    final sb = StringBuffer();
    for (final b in bytes) {
      sb.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return sb.toString();
  }

  static List<int> _hexToBytes(String hex) {
    final clean = hex.trim();
    if (clean.length.isOdd) return const [];
    final out = <int>[];
    for (int i = 0; i < clean.length; i += 2) {
      out.add(int.parse(clean.substring(i, i + 2), radix: 16));
    }
    return out;
  }
}
