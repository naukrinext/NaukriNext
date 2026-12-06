import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../security/security_validators.dart';

/// Lightweight, synchronous-read local cache backed by SharedPreferences.
/// Degrades to safe in-memory / no-op when uninitialized (e.g., widget tests).
class LocalAppCache {
  LocalAppCache._();

  static SharedPreferences? _prefs;
  static String? _lastUid;

  static Future<void> init() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      _lastUid = _prefs?.getString('naukri_last_uid');
    } catch (_) {
      _prefs = null;
    }
  }

  static void setLastUid(String? uid) {
    _lastUid = uid;
    final p = _prefs;
    if (p == null) return;
    if (uid == null || uid.isEmpty) {
      p.remove('naukri_last_uid');
    } else {
      p.setString('naukri_last_uid', uid);
    }
  }

  static Map<String, dynamic>? getBootMap(String uid) {
    return _readJsonMap('boot_$uid');
  }

  static void saveBootMap(String uid, Map<String, dynamic> raw) {
    setLastUid(uid);
    _writeJson('boot_$uid', SecurityValidators.redactSensitiveCacheMap(raw));
  }

  static Map<String, dynamic>? getSeekerBundle(String uid) {
    return _readJsonMap('seeker_bundle_$uid');
  }

  static void saveSeekerBundle(String uid, Map<String, dynamic> raw) {
    _writeJson('seeker_bundle_$uid', SecurityValidators.redactSensitiveCacheMap(raw));
  }

  static Map<String, dynamic>? getTaxonomy() {
    final p = _prefs;
    if (p == null) return null;
    final ts = p.getInt('taxonomy_ts') ?? 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - ts > const Duration(hours: 12).inMilliseconds) {
      return null;
    }
    return _readJsonMap('taxonomy_v1');
  }

  static void saveTaxonomy(Map<String, dynamic> raw) {
    final p = _prefs;
    if (p == null) return;
    p.setInt('taxonomy_ts', DateTime.now().millisecondsSinceEpoch);
    _writeJson('taxonomy_v1', raw);
  }

  static List<Map<String, dynamic>>? getDashboardJobs() {
    final p = _prefs;
    if (p == null) return null;
    final ts = p.getInt('dash_jobs_ts') ?? 0;
    if (DateTime.now().millisecondsSinceEpoch - ts > const Duration(minutes: 30).inMilliseconds) {
      return null;
    }
    final raw = p.getString('dash_jobs_v1');
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
    } catch (_) {}
    return null;
  }

  static void saveDashboardJobs(List<dynamic> rawRows) {
    final p = _prefs;
    if (p == null) return;
    try {
      p.setInt('dash_jobs_ts', DateTime.now().millisecondsSinceEpoch);
      p.setString('dash_jobs_v1', jsonEncode(rawRows));
    } catch (_) {}
  }

  static Future<void> clearUser(String? uid) async {
    final p = _prefs;
    final target = uid ?? _lastUid;
    _lastUid = null;
    if (p == null) return;
    await p.remove('naukri_last_uid');
    await p.remove('dash_jobs_v1');
    await p.remove('dash_jobs_ts');
    if (target != null && target.isNotEmpty) {
      await p.remove('boot_$target');
      await p.remove('seeker_bundle_$target');
    }
    // Sweep any stale cached user bundles from localStorage on sign-out / account switch
    for (final k in p.getKeys().toList()) {
      if (k.startsWith('boot_') || k.startsWith('seeker_bundle_')) {
        await p.remove(k);
      }
    }
  }

  static Map<String, dynamic>? _readJsonMap(String key) {
    final p = _prefs;
    if (p == null) return null;
    final raw = p.getString(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return null;
  }

  static void _writeJson(String key, Map<String, dynamic> data) {
    final p = _prefs;
    if (p == null) return;
    try {
      p.setString(key, jsonEncode(data));
    } catch (_) {}
  }
}
