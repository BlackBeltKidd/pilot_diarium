import 'dart:convert';
import 'package:crypto/crypto.dart';

class AuditChainPayload {
  final String canonicalJson;
  final String eventHash;

  const AuditChainPayload({
    required this.canonicalJson,
    required this.eventHash,
  });
}

class AuditChainVerification {
  final bool isValid;
  final int checkedEntries;
  final String headHash;
  final int? brokenAtSeq;
  final String? reason;

  const AuditChainVerification({
    required this.isValid,
    required this.checkedEntries,
    required this.headHash,
    this.brokenAtSeq,
    this.reason,
  });
}

/// Deterministic canonical JSON serializer + SHA-256 tamper-evident hash chain.
class AuditChainService {
  static const String genesisHash = 'GENESIS';

  /// Recursively serializes maps with alphabetically sorted keys so
  /// logically identical records always produce the exact same hash.
  static String canonicalStringify(dynamic value) {
    if (value == null || value is num || value is bool || value is String) {
      return jsonEncode(value);
    }
    if (value is List) {
      return '[${value.map(canonicalStringify).join(',')}]';
    }
    if (value is Map) {
      final sortedKeys = value.keys.map((k) => k.toString()).toList()..sort();
      final entries = <String>[];
      for (final key in sortedKeys) {
        final rawVal = value.containsKey(key) ? value[key] : null;
        entries.add('${jsonEncode(key)}:${canonicalStringify(rawVal)}');
      }
      return '{${entries.join(',')}}';
    }
    return jsonEncode(value.toString());
  }

  static String sha256Hex(String input) {
    return sha256.convert(utf8.encode(input)).toString();
  }

  static AuditChainPayload buildNextEntry({
    required String prevHash,
    required Map<String, dynamic> payload,
  }) {
    final canonical = canonicalStringify(payload);
    final hash = sha256Hex('$prevHash|$canonical');
    return AuditChainPayload(
      canonicalJson: canonical,
      eventHash: hash,
    );
  }

  /// Replays the entire audit_chain table from seqNo = 1 to detect any
  /// out-of-band modification, deletion, or reordering.
  static AuditChainVerification verifyChain(
    List<Map<String, dynamic>> rows,
  ) {
    String expectedPrev = genesisHash;
    int checked = 0;

    for (final row in rows) {
      final seqNo = int.tryParse(row['seqNo']?.toString() ?? '') ?? -1;
      final prevHash = row['prevHash']?.toString() ?? '';
      final canonical = row['payloadCanonicalJson']?.toString() ?? '';
      final storedHash = row['eventHash']?.toString() ?? '';

      if (prevHash != expectedPrev) {
        return AuditChainVerification(
          isValid: false,
          checkedEntries: checked,
          headHash: expectedPrev,
          brokenAtSeq: seqNo,
          reason: 'PREV_HASH_MISMATCH',
        );
      }

      final recomputed = sha256Hex('$prevHash|$canonical');
      if (recomputed != storedHash) {
        return AuditChainVerification(
          isValid: false,
          checkedEntries: checked,
          headHash: expectedPrev,
          brokenAtSeq: seqNo,
          reason: 'PAYLOAD_TAMPERED',
        );
      }

      expectedPrev = storedHash;
      checked++;
    }

    return AuditChainVerification(
      isValid: true,
      checkedEntries: checked,
      headHash: expectedPrev,
    );
  }
}
