import 'dart:convert';
import 'dart:math'; 
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

class AuthService {
  /// -------------------------------------------
  /// GOOGLE SIGN IN (Updated for v7.0+)
  /// -------------------------------------------
  static Future<UserCredential?> signInWithGoogle() async {
    try {
      // 1. Initialize the singleton
      final googleSignIn = GoogleSignIn.instance;
      await googleSignIn.initialize();

      // 2. Trigger the authentication flow 
      // (We removed the explicit type and the '?', letting Dart infer the non-nullable account!)
      final googleUser = await googleSignIn.authenticate();

      // 3. Obtain the auth details
      final googleAuth = googleUser.authentication;

      // 4. Create a new credential for Firebase
      final credential = GoogleAuthProvider.credential(
        idToken: googleAuth.idToken,
      );

      // 5. Sign in to Firebase with that credential
      return await FirebaseAuth.instance.signInWithCredential(credential);
    } catch (e) {
      // --> THE FIX: If the user simply closed the popup, silently return null 
      // instead of throwing a red error to the screen!
      if (e.toString().toLowerCase().contains('canceled')) {
        return null;
      }
      throw Exception("Google Sign-In Failed: $e");
    }
  }

  /// -------------------------------------------
  /// APPLE SIGN IN
  /// -------------------------------------------
  static Future<UserCredential?> signInWithApple() async {
    try {
      // 1. Apple requires a hashed "nonce" for security
      final rawNonce = _generateNonce();
      final nonce = sha256.convert(utf8.encode(rawNonce)).toString();

      // 2. Request the Apple ID credential
      final appleCredential = await SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
        nonce: nonce,
      );

      // 3. Create the Firebase credential
      final oauthCredential = OAuthProvider('apple.com').credential(
        idToken: appleCredential.identityToken,
        rawNonce: rawNonce,
      );

      // 4. Sign in to Firebase
      return await FirebaseAuth.instance.signInWithCredential(oauthCredential);
    } catch (e) {
      throw Exception("Apple Sign-In Failed: $e");
    }
  }

  /// Helper function to generate a random string for Apple's security check
  static String _generateNonce([int length = 32]) {
    const charset = '0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._';
    final random = Random.secure();
    return List.generate(length, (_) => charset[random.nextInt(charset.length)]).join();
  }
}