import 'package:cryptography/cryptography.dart' as crypto_ed;
import 'package:flutter_test/flutter_test.dart';
import 'package:pilot_diarium/crypto/ed25519_signer.dart';

void main() {
  group('Phase 4A: Ed25519 Endorsement Sealing & 89 FR 80020 REED', () {
    test('Signs and verifies endorsement, and rejects altered text', () async {
      final keyPair = await crypto_ed.Ed25519().newKeyPair();
      final endorsement = {
        'typeTitle': 'Completion of a flight review',
        'fullText':
            'I certify that Jane A. Doe has satisfactorily completed a flight review of 14 CFR § 61.56(a) on 12/22/2026.',
        'studentName': 'Jane A. Doe',
        'studentCert': '4123456',
        'aircraft': 'C172',
        'instructorName': 'Carlos Rivera',
        'cfiNumber': '3891234CFI',
        'cfiReEndDate': '12/2028',
        'date': '2026-12-22',
      };

      final proof = await Ed25519Signer.signPayload(
        endorsement,
        keyPair: keyPair,
      );

      expect(proof.publicKeyHex.length, 64); // 32 bytes hex
      expect(proof.shortSealId, startsWith('PD-'));

      final verified = await Ed25519Signer.verifyEndorsement(
        endorsementFields: endorsement,
        signedAtUtc: proof.signedAtUtc,
        expectedPayloadSha256: proof.payloadSha256,
        publicKeyHex: proof.publicKeyHex,
        signatureB64: proof.signatureB64,
      );
      expect(verified, isTrue);

      // Tampering with even one character of endorsement text must fail
      final tampered = Map<String, dynamic>.from(endorsement);
      tampered['cfiNumber'] = '9999999CFI';

      final tamperedCheck = await Ed25519Signer.verifyEndorsement(
        endorsementFields: tampered,
        signedAtUtc: proof.signedAtUtc,
        expectedPayloadSha256: proof.payloadSha256,
        publicKeyHex: proof.publicKeyHex,
        signatureB64: proof.signatureB64,
      );
      expect(tamperedCheck, isFalse);
    });

    test('Validates FAA 89 FR 80020 CFI REED (MM/YYYY) format', () {
      expect(Ed25519Signer.isValidReEndDate('12/2027'), isTrue);
      expect(Ed25519Signer.isValidReEndDate('01/2029'), isTrue);
      expect(Ed25519Signer.isValidReEndDate('13/2027'), isFalse);
      expect(Ed25519Signer.isValidReEndDate('Exp. 12/25'), isFalse);
    });
  });
}
