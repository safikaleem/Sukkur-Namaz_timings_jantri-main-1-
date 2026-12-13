import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Lightweight Firebase Email/Password authentication service (REST API)
/// exclusively for the app Owner / Developer to authorize protected
/// `app_config` Firestore writes (Announcements, Hijri Dates, App Update Popup,
/// and Imam Notice settings) without requiring extra native SDK plugins.
class FirebaseOwnerAuthService {
  FirebaseOwnerAuthService._();
  static final FirebaseOwnerAuthService instance = FirebaseOwnerAuthService._();

  // Public Firebase Web/Android client API key for project `sukkur-salah`
  // (matches android/app/google-services.json).
  static const String _apiKey = String.fromEnvironment('FIREBASE_API_KEY');

  static const String _prefKeyIdToken = 'owner_fb_id_token';
  static const String _prefKeyRefreshToken = 'owner_fb_refresh_token';
  static const String _prefKeyExpiresAtMs = 'owner_fb_expires_at_ms';
  static const String _prefKeyEmail = 'owner_fb_email';
  static const String _prefKeyUid = 'owner_fb_uid';

  Future<bool> isSignedIn() async {
    final prefs = await SharedPreferences.getInstance();
    final refresh = prefs.getString(_prefKeyRefreshToken);
    return refresh != null && refresh.isNotEmpty;
  }

  Future<String?> getSignedInEmail() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_prefKeyEmail);
  }

  Future<void> signOut() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefKeyIdToken);
    await prefs.remove(_prefKeyRefreshToken);
    await prefs.remove(_prefKeyExpiresAtMs);
    await prefs.remove(_prefKeyEmail);
    await prefs.remove(_prefKeyUid);
  }

  /// Signs in with Firebase Email/Password and caches the ID + refresh tokens locally.
  Future<({bool success, String message})> signIn({
    required String email,
    required String password,
  }) async {
    if (_apiKey.isEmpty) {
      return (success: false, message: 'Firebase API key missing from this build.');
    }
    final cleanEmail = email.trim();
    if (cleanEmail.isEmpty || password.isEmpty) {
      return (success: false, message: 'Please enter both email and password.');
    }

    try {
      final url = Uri.parse(
        'https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=$_apiKey',
      );
      final res = await http
          .post(
            url,
            headers: const {'Content-Type': 'application/json'},
            body: json.encode({
              'email': cleanEmail,
              'password': password,
              'returnSecureToken': true,
            }),
          )
          .timeout(const Duration(seconds: 12));

      final data = json.decode(res.body);
      if (res.statusCode >= 200 &&
          res.statusCode < 300 &&
          data is Map<String, dynamic> &&
          data['idToken'] != null &&
          data['refreshToken'] != null) {
        final idToken = data['idToken'].toString();
        final refreshToken = data['refreshToken'].toString();
        final expiresInSec = int.tryParse(data['expiresIn']?.toString() ?? '') ?? 3600;
        final expiresAtMs =
            DateTime.now().millisecondsSinceEpoch + (expiresInSec * 1000);
        final uid = data['localId']?.toString() ?? '';

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_prefKeyIdToken, idToken);
        await prefs.setString(_prefKeyRefreshToken, refreshToken);
        await prefs.setInt(_prefKeyExpiresAtMs, expiresAtMs);
        await prefs.setString(_prefKeyEmail, cleanEmail);
        await prefs.setString(_prefKeyUid, uid);

        return (
          success: true,
          message: 'Owner Cloud Login active ($cleanEmail)',
        );
      }

      String errCode = 'Login failed (${res.statusCode})';
      if (data is Map<String, dynamic> && data['error'] is Map) {
        final rawMsg = data['error']['message']?.toString() ?? '';
        if (rawMsg.contains('INVALID_LOGIN_CREDENTIALS') ||
            rawMsg.contains('INVALID_PASSWORD') ||
            rawMsg.contains('EMAIL_NOT_FOUND')) {
          errCode = 'Incorrect email or password.';
        } else if (rawMsg.contains('TOO_MANY_ATTEMPTS')) {
          errCode = 'Too many failed attempts. Please wait a few minutes.';
        } else if (rawMsg.isNotEmpty) {
          errCode = rawMsg;
        }
      }
      return (success: false, message: errCode);
    } catch (e) {
      return (success: false, message: 'Network error signing in: $e');
    }
  }

  /// Returns a valid Firebase ID token, refreshing automatically when near expiry.
  Future<String?> getValidIdToken() async {
    final prefs = await SharedPreferences.getInstance();
    final cachedToken = prefs.getString(_prefKeyIdToken);
    final expiresAtMs = prefs.getInt(_prefKeyExpiresAtMs) ?? 0;
    final nowMs = DateTime.now().millisecondsSinceEpoch;

    // Reuse cached token if more than 2 minutes remain
    if (cachedToken != null &&
        cachedToken.isNotEmpty &&
        expiresAtMs - nowMs > 120000) {
      return cachedToken;
    }

    if (_apiKey.isEmpty) return null;
    final refreshToken = prefs.getString(_prefKeyRefreshToken);
    if (refreshToken == null || refreshToken.isEmpty) {
      return null;
    }

    try {
      final url = Uri.parse(
        'https://securetoken.googleapis.com/v1/token?key=$_apiKey',
      );
      final res = await http
          .post(
            url,
            headers: const {
              'Content-Type': 'application/x-www-form-urlencoded',
            },
            body: {
              'grant_type': 'refresh_token',
              'refresh_token': refreshToken,
            },
          )
          .timeout(const Duration(seconds: 10));

      if (res.statusCode >= 200 && res.statusCode < 300) {
        final data = json.decode(res.body);
        if (data is Map<String, dynamic> && data['id_token'] != null) {
          final newToken = data['id_token'].toString();
          final newRefresh = data['refresh_token']?.toString() ?? refreshToken;
          final expiresInSec =
              int.tryParse(data['expires_in']?.toString() ?? '') ?? 3600;
          final newExpiresAtMs =
              DateTime.now().millisecondsSinceEpoch + (expiresInSec * 1000);

          await prefs.setString(_prefKeyIdToken, newToken);
          await prefs.setString(_prefKeyRefreshToken, newRefresh);
          await prefs.setInt(_prefKeyExpiresAtMs, newExpiresAtMs);
          return newToken;
        }
      } else if (res.statusCode == 400 || res.statusCode == 401) {
        final body = res.body;
        if (body.contains('TOKEN_EXPIRED') ||
            body.contains('INVALID_REFRESH_TOKEN') ||
            body.contains('USER_DISABLED') ||
            body.contains('USER_NOT_FOUND')) {
          await signOut();
        }
      }
    } catch (e) {
      debugPrint('FirebaseOwnerAuthService token refresh failed: $e');
    }

    return null;
  }

  /// Returns HTTP JSON headers with `Authorization: Bearer <idToken>` when signed in.
  Future<Map<String, String>> authHeaders() async {
    final token = await getValidIdToken();
    return {
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  /// Shows a reusable Owner Cloud Login / Sign-Out dialog for Developer screens.
  static Future<bool> showOwnerLoginDialog(BuildContext context) async {
    final signedEmail = await instance.getSignedInEmail();
    final isAlreadySignedIn = await instance.isSignedIn();
    if (!context.mounted) return false;

    final emailCtrl = TextEditingController(
      text: (signedEmail != null && signedEmail.isNotEmpty)
          ? signedEmail
          : 'mmsafiullah@yahoo.com',
    );
    final passCtrl = TextEditingController();
    bool obscure = true;
    bool isBusy = false;
    String? errorMsg;
    bool changed = false;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.verified_user_rounded, color: Color(0xFF1B4332)),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Owner Cloud Login',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isAlreadySignedIn
                      ? 'Signed in as ${signedEmail ?? "Owner"}. Your phone automatically refreshes its secure token for Announcements, Hijri Dates, App Update Popup, and Imam Notices.'
                      : 'Sign in once with your Firebase Owner email & password to authorize protected Cloud Firestore writes.',
                  style: const TextStyle(fontSize: 12.5, height: 1.4),
                ),
                if (!isAlreadySignedIn) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(
                      labelText: 'Owner Email',
                      prefixIcon: const Icon(Icons.email_outlined, size: 18),
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: passCtrl,
                    obscureText: obscure,
                    decoration: InputDecoration(
                      labelText: 'Password',
                      prefixIcon: const Icon(Icons.lock_outline_rounded, size: 18),
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      suffixIcon: IconButton(
                        icon: Icon(
                          obscure ? Icons.visibility_off : Icons.visibility,
                          size: 19,
                        ),
                        onPressed: () =>
                            setDialogState(() => obscure = !obscure),
                      ),
                    ),
                  ),
                ],
                if (errorMsg != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    errorMsg!,
                    style: const TextStyle(
                      color: Color(0xFFB00020),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isBusy ? null : () => Navigator.pop(dialogCtx),
              child: const Text('Close'),
            ),
            if (isAlreadySignedIn)
              TextButton(
                onPressed: isBusy
                    ? null
                    : () async {
                        await instance.signOut();
                        changed = true;
                        if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                      },
                child: const Text(
                  'Sign Out',
                  style: TextStyle(color: Color(0xFFB00020)),
                ),
              )
            else
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1B4332),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: isBusy
                    ? null
                    : () async {
                        setDialogState(() {
                          isBusy = true;
                          errorMsg = null;
                        });
                        final res = await instance.signIn(
                          email: emailCtrl.text,
                          password: passCtrl.text,
                        );
                        if (!dialogCtx.mounted) return;
                        if (res.success) {
                          changed = true;
                          Navigator.pop(dialogCtx);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(res.message),
                                backgroundColor: const Color(0xFF1B4332),
                              ),
                            );
                          }
                        } else {
                          setDialogState(() {
                            isBusy = false;
                            errorMsg = res.message;
                          });
                        }
                      },
                child: isBusy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Sign In'),
              ),
          ],
        ),
      ),
    );

    emailCtrl.dispose();
    passCtrl.dispose();
    return changed;
  }
}
