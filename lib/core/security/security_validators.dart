import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../app/theme/naukri_colors.dart';

enum UploadKind {
  image,
  resume,
  kycDocument,
}

class SecurityValidationResult {
  const SecurityValidationResult.ok()
      : isValid = true,
        error = null;
  const SecurityValidationResult.fail(this.error) : isValid = false;

  final bool isValid;
  final String? error;
}

/// Central security validators, upload magic-byte verification, URL scheme
/// sanitization, PII redaction, and PostgREST token defense utilities.
class SecurityValidators {
  SecurityValidators._();

  static const int maxImageBytes = 3 * 1024 * 1024; // 3 MB
  static const int maxResumeBytes = 8 * 1024 * 1024; // 8 MB
  static const int maxKycBytes = 10 * 1024 * 1024; // 10 MB

  static const Set<String> _disposableDomains = {
    'mailinator.com',
    '10minutemail.com',
    'guerrillamail.com',
    'tempmail.com',
    'yopmail.com',
    'throwawaymail.com',
    'trashmail.com',
    'sharklasers.com',
    'getnada.com',
    'dispostable.com',
  };

  static const Set<String> _freePersonalDomains = {
    'gmail.com',
    'yahoo.com',
    'yahoo.co.in',
    'hotmail.com',
    'outlook.com',
    'live.com',
    'aol.com',
    'icloud.com',
    'proton.me',
    'protonmail.com',
    'rediffmail.com',
  };

  static const Set<String> _weakPasswords = {
    'password',
    'password123',
    '12345678',
    '123456789',
    'qwerty123',
    'admin123',
    'welcome123',
    'letmein123',
  };

  static String extractEmailDomain(String email) {
    final clean = email.trim().toLowerCase();
    final idx = clean.lastIndexOf('@');
    if (idx <= 0 || idx >= clean.length - 1) return '';
    return clean.substring(idx + 1);
  }

  static bool isValidEmailFormat(String? email) {
    final clean = email?.trim() ?? '';
    return RegExp(r'^[A-Z0-9._%+\-]+@[A-Z0-9.\-]+\.[A-Z]{2,}$', caseSensitive: false).hasMatch(clean);
  }

  static bool isDisposableEmail(String email) {
    final domain = extractEmailDomain(email);
    return domain.isNotEmpty && _disposableDomains.contains(domain);
  }

  static bool isFreePersonalDomain(String emailOrDomain) {
    final raw = emailOrDomain.trim().toLowerCase();
    final domain = raw.contains('@') ? extractEmailDomain(raw) : raw;
    return domain.isNotEmpty && _freePersonalDomains.contains(domain);
  }

  /// Validates new registration password complexity.
  static String? validateRegistrationPassword(String? pwd) {
    final p = pwd ?? '';
    if (p.length < 8) return 'Use at least 8 characters';
    if (p.trim().isEmpty || p != p.trim()) return 'Remove leading or trailing spaces';
    if (_weakPasswords.contains(p.toLowerCase())) return 'Password is too common; choose a stronger one';
    final hasUpper = RegExp(r'[A-Z]').hasMatch(p);
    final hasLower = RegExp(r'[a-z]').hasMatch(p);
    final hasDigitOrSymbol = RegExp(r'[0-9!@#$%^&*(),.?":{}|<>_\-]').hasMatch(p);
    if (!hasUpper || !hasLower || !hasDigitOrSymbol) {
      return 'Include uppercase, lowercase, and a number or symbol';
    }
    return null;
  }

  /// Strict HTTP(S) external URL parser preventing javascript:, data:, file:,
  /// vbscript:, control chars, and @ userinfo credential spoofing.
  static Uri? parseSafeExternalUri(String? raw) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty || trimmed.length > 2048) return null;
    if (RegExp(r'[\x00-\x1F\x7F]').hasMatch(trimmed)) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme || !uri.hasAuthority) return null;
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'https' && scheme != 'http') return null;
    if (uri.host.trim().isEmpty || uri.userInfo.isNotEmpty) return null;
    return uri;
  }

  /// Launches a URL only after passing strict safe external URI validation.
  static Future<bool> launchSafeUrl(BuildContext context, String? raw) async {
    final uri = parseSafeExternalUri(raw);
    if (uri == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Blocked unsafe or invalid external URL (only verified HTTP/HTTPS links are allowed).'),
            backgroundColor: NaukriColors.rose,
          ),
        );
      }
      return false;
    }
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  /// Sanitizes user filenames against path traversal and generates collision-safe object key.
  static String safeStorageObjectKey(String prefixFolder, String originalFileName) {
    final folder = prefixFolder.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
    final baseName = originalFileName.split('/').last.split(r'\').last.trim();
    final safeName = baseName
        .replaceAll('..', '_')
        .replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_')
        .replaceAll(RegExp(r'_+'), '_');
    final finalName = safeName.isEmpty ? 'upload.bin' : safeName;
    final trimmedName = finalName.length > 80 ? finalName.substring(finalName.length - 80) : finalName;
    return '$folder/${DateTime.now().millisecondsSinceEpoch}_$trimmedName';
  }

  /// Verifies extension allowlist, size limit, and magic byte signatures to block
  /// spoofed executables, HTML/SVG XSS uploads, or oversized payloads.
  static SecurityValidationResult validateUploadFile({
    required String fileName,
    required Uint8List bytes,
    required UploadKind kind,
  }) {
    if (bytes.isEmpty) {
      return const SecurityValidationResult.fail('Selected file is empty.');
    }
    final cleanName = fileName.trim().toLowerCase();
    final ext = cleanName.contains('.') ? cleanName.split('.').last : '';

    switch (kind) {
      case UploadKind.image:
        if (!const {'png', 'jpg', 'jpeg', 'webp'}.contains(ext)) {
          return const SecurityValidationResult.fail('Only PNG, JPG, and WEBP images are allowed (SVG/HTML blocked).');
        }
        if (bytes.length > maxImageBytes) {
          return const SecurityValidationResult.fail('Image exceeds the 3 MB security limit.');
        }
        if (!_matchesImageMagic(ext, bytes)) {
          return const SecurityValidationResult.fail('Image file signature does not match PNG/JPG/WEBP format.');
        }
        return const SecurityValidationResult.ok();

      case UploadKind.resume:
        if (!const {'pdf', 'docx', 'doc', 'rtf', 'txt'}.contains(ext)) {
          return const SecurityValidationResult.fail('Only PDF, DOCX, DOC, RTF, or TXT resumes are allowed.');
        }
        if (bytes.length > maxResumeBytes) {
          return const SecurityValidationResult.fail('Resume file exceeds the 8 MB limit.');
        }
        if (!_matchesDocumentMagic(ext, bytes)) {
          return const SecurityValidationResult.fail('Resume content header does not match its file extension.');
        }
        return const SecurityValidationResult.ok();

      case UploadKind.kycDocument:
        if (!const {'pdf', 'png', 'jpg', 'jpeg'}.contains(ext)) {
          return const SecurityValidationResult.fail('Only PDF, PNG, or JPG KYC documents are allowed.');
        }
        if (bytes.length > maxKycBytes) {
          return const SecurityValidationResult.fail('KYC document exceeds the 10 MB limit.');
        }
        final ok = ext == 'pdf' ? _isPdf(bytes) : _matchesImageMagic(ext, bytes);
        if (!ok) {
          return const SecurityValidationResult.fail('KYC file signature could not be verified.');
        }
        return const SecurityValidationResult.ok();
    }
  }

  static bool _isPdf(Uint8List b) =>
      b.length >= 5 && b[0] == 0x25 && b[1] == 0x50 && b[2] == 0x44 && b[3] == 0x46 && b[4] == 0x2D;

  static bool _isPng(Uint8List b) =>
      b.length >= 8 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47 && b[4] == 0x0D && b[5] == 0x0A && b[6] == 0x1A && b[7] == 0x0A;

  static bool _isJpeg(Uint8List b) => b.length >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF;

  static bool _isWebp(Uint8List b) =>
      b.length >= 12 &&
      b[0] == 0x52 &&
      b[1] == 0x49 &&
      b[2] == 0x46 &&
      b[3] == 0x46 &&
      b[8] == 0x57 &&
      b[9] == 0x45 &&
      b[10] == 0x42 &&
      b[11] == 0x50;

  static bool _matchesImageMagic(String ext, Uint8List b) {
    if (ext == 'png') return _isPng(b);
    if (ext == 'jpg' || ext == 'jpeg') return _isJpeg(b);
    if (ext == 'webp') return _isWebp(b);
    return false;
  }

  static bool _matchesDocumentMagic(String ext, Uint8List b) {
    if (ext == 'pdf') return _isPdf(b);
    if (ext == 'docx') return b.length >= 4 && b[0] == 0x50 && b[1] == 0x4B && b[2] == 0x03 && b[3] == 0x04;
    if (ext == 'doc') {
      final isOle = b.length >= 4 && b[0] == 0xD0 && b[1] == 0xCF && b[2] == 0x11 && b[3] == 0xE0;
      final isZip = b.length >= 4 && b[0] == 0x50 && b[1] == 0x4B && b[2] == 0x03 && b[3] == 0x04;
      final isRtf = b.length >= 5 && b[0] == 0x7B && b[1] == 0x5C && b[2] == 0x72 && b[3] == 0x74 && b[4] == 0x66;
      return isOle || isZip || isRtf;
    }
    if (ext == 'rtf') {
      return b.length >= 5 && b[0] == 0x7B && b[1] == 0x5C && b[2] == 0x72 && b[3] == 0x74 && b[4] == 0x66;
    }
    if (ext == 'txt') {
      final head = b.sublist(0, b.length > 512 ? 512 : b.length);
      if (head.contains(0)) return false;
      final lowerHead = String.fromCharCodes(head).toLowerCase();
      if (lowerHead.contains('<script') || lowerHead.contains('<!doctype html') || lowerHead.contains('<svg')) {
        return false;
      }
      return true;
    }
    return false;
  }

  /// Strips unsafe PostgREST filter syntax characters from dynamic search tokens.
  static String sanitizePostgrestToken(String raw) {
    return raw.replaceAll(RegExp(r'[,().;*\\]'), ' ').trim();
  }

  /// Redacts sensitive PII fields before persisting boot/profile cache into web storage.
  static Map<String, dynamic> redactSensitiveCacheMap(Map<String, dynamic> input) {
    const blockedKeys = {
      'parsed_text',
      'parsed_json',
      'date_of_birth',
      'pan',
      'aadhaar',
      'doc_number_masked',
      'password',
      'access_token',
      'refresh_token',
    };
    final out = <String, dynamic>{};
    for (final entry in input.entries) {
      if (blockedKeys.contains(entry.key)) continue;
      final v = entry.value;
      if (v is Map) {
        out[entry.key] = redactSensitiveCacheMap(Map<String, dynamic>.from(v));
      } else if (v is List) {
        out[entry.key] = v.map((item) {
          if (item is Map) return redactSensitiveCacheMap(Map<String, dynamic>.from(item));
          return item;
        }).toList();
      } else {
        out[entry.key] = v;
      }
    }
    return out;
  }

  /// Sanitizes exception messages shown in auth UI to prevent schema/trace leakage.
  static String friendlyAuthError(Object err) {
    final msg = err.toString().toLowerCase();
    if (msg.contains('invalid login credentials') || msg.contains('invalid_credentials')) {
      return 'Incorrect email or password. Please try again.';
    }
    if (msg.contains('rate limit') || msg.contains('too many')) {
      return 'Too many attempts. Please wait a minute before trying again.';
    }
    if (msg.contains('not confirmed')) {
      return 'Please verify your email before signing in.';
    }
    if (msg.contains('already registered')) {
      return 'An account with this email already exists.';
    }
    if (msg.contains('weak') || msg.contains('password')) {
      return 'Please choose a stronger password (min 8 chars with upper, lower, and digit/symbol).';
    }
    return 'Authentication could not be completed. Please try again.';
  }
}
