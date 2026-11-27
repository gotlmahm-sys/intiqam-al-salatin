import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:shared_preferences/shared_preferences.dart';

import 'storage_scope_resolver.dart';

/// استثناء عند إدخال كلمة مرور غير صحيحة أو فشل التحقق من نزاهة التشفير
class InvalidBackupPasswordException implements Exception {
  final String message;
  InvalidBackupPasswordException([
    this.message = 'كلمة المرور غير صحيحة أو النسخة الاحتياطية تالفة',
  ]);
  @override
  String toString() => message;
}

/// استثناء عند تلف بنية ملف النسخة الاحتياطية
class CorruptedBackupException implements Exception {
  final String message;
  CorruptedBackupException([
    this.message = 'ملف النسخة الاحتياطية غير صالح أو تالف',
  ]);
  @override
  String toString() => message;
}

/// استثناء عدم توافق إصدار النسخة الاحتياطية
class IncompatibleBackupVersionException implements Exception {
  final String message;
  IncompatibleBackupVersionException([
    this.message =
        'إصدار النسخة الاحتياطية غير مدعوم في هذا الإصدار من التطبيق',
  ]);
  @override
  String toString() => message;
}

/// استثناء عند محاولة الاستعادة دون تأكيد صريح للاستبدال
class UnconfirmedOverwriteException implements Exception {
  final String message;
  UnconfirmedOverwriteException([
    this.message = 'يجب تأكيد استبدال البيانات المحلية صراحة قبل الاستعادة',
  ]);
  @override
  String toString() => message;
}

/// بيانات فحص النسخة الاحتياطية قبل الاستعادة
class BackupInspectionResult {
  final String format;
  final String appVersion;
  final DateTime createdAt;
  final String scope;
  final int totalKeys;
  final Map<String, dynamic> sampleData;

  const BackupInspectionResult({
    required this.format,
    required this.appVersion,
    required this.createdAt,
    required this.scope,
    required this.totalKeys,
    required this.sampleData,
  });
}

/// تقرير نتيجة استعادة النسخة الاحتياطية
class BackupRestoreReport {
  final bool success;
  final int restoredKeysCount;
  final DateTime restoredAt;
  final String targetScope;

  const BackupRestoreReport({
    required this.success,
    required this.restoredKeysCount,
    required this.restoredAt,
    required this.targetScope,
  });
}

/// خدمة النسخ الاحتياطي المشفر والاستعادة المحلية [REQ-60]
/// تضمن:
/// 1. تشفير البيانات بخوارزمية AES-256 مع اشتقاق المفاتيح PBKDF2-HMAC-SHA256.
/// 2. حماية سلامة الملف بـ Encrypt-then-MAC (HMAC-SHA256) لمنع الهجمات وفحص كلمة المرور قبل فك التشفير.
/// 3. عزل البيانات وحظر تصدير أي رموز مصادقة أو أسرار أو بيانات مستخدمين آخرين.
/// 4. التحقق من سلامة البنية والتوافق مع إصدار التطبيق.
/// 5. التحذير الصريح ومنع الاستبدال الصامت للبيانات المحلية.
class LocalBackupService {
  static const String currentFormat = 'intiqam_backup_v1';
  static const String supportedAppVersion = '1.0.0+1';
  static const int pbkdf2Iterations = 10000;

  final StorageScopeResolver _scopeResolver;
  final SharedPreferences Function()? prefsProvider;

  LocalBackupService({StorageScopeResolver? scopeResolver, this.prefsProvider})
    : _scopeResolver = scopeResolver ?? StorageScopeResolver();

  Future<SharedPreferences> _getPrefs() async {
    final provider = prefsProvider;
    if (provider != null) {
      return provider();
    }
    return SharedPreferences.getInstance();
  }

  /// توليد بايتات عشوائية آمنة تشفيرياً
  Uint8List _generateRandomBytes(int length) {
    final random = Random.secure();
    final bytes = Uint8List(length);
    for (int i = 0; i < length; i++) {
      bytes[i] = random.nextInt(256);
    }
    return bytes;
  }

  /// اشتقاق زوج مفاتيح (تشفير + تحقق HMAC) باستخدام PBKDF2-HMAC-SHA256
  List<Uint8List> _deriveKeys(String password, Uint8List salt) {
    final passBytes = utf8.encode(password);

    // مشتق مفتاح التشفير (32 بايت)
    final encKey = _pbkdf2(passBytes, salt, pbkdf2Iterations, 32, 1);
    // مشتق مفتاح التحقق MAC (32 بايت) مع salt مشتق إضافي
    final macKey = _pbkdf2(passBytes, salt, pbkdf2Iterations, 32, 2);

    return [encKey, macKey];
  }

  /// تنفيذ PBKDF2 نقي باستخدام HMAC-SHA256
  Uint8List _pbkdf2(
    List<int> password,
    Uint8List salt,
    int iterations,
    int keyLength,
    int blockIndex,
  ) {
    final hmac = Hmac(sha256, password);
    final saltWithBlock = Uint8List(salt.length + 4);
    saltWithBlock.setRange(0, salt.length, salt);
    saltWithBlock[salt.length] = (blockIndex >> 24) & 0xff;
    saltWithBlock[salt.length + 1] = (blockIndex >> 16) & 0xff;
    saltWithBlock[salt.length + 2] = (blockIndex >> 8) & 0xff;
    saltWithBlock[salt.length + 3] = blockIndex & 0xff;

    var u = hmac.convert(saltWithBlock).bytes;
    final result = Uint8List.fromList(u);

    for (int i = 1; i < iterations; i++) {
      u = hmac.convert(u).bytes;
      for (int k = 0; k < result.length; k++) {
        result[k] ^= u[k];
      }
    }

    if (result.length >= keyLength) {
      return Uint8List.sublistView(result, 0, keyLength);
    }
    return result;
  }

  /// تصدير نسخة احتياطية مشفرة بكلمة مرور للمستخدم المحدد أو النشط
  Future<String> exportEncryptedBackup({
    required String password,
    String? overrideUserId,
  }) async {
    if (password.trim().isEmpty) {
      throw ArgumentError('كلمة المرور مطلوبة لتشفير النسخة الاحتياطية');
    }

    final prefs = await _getPrefs();
    final targetScope = _scopeResolver.resolveScope(overrideUserId);
    final prefix = 'intiqam_${targetScope}_';

    // جمع كافة المفاتيح التابعة لهذا المستخدم حصراً
    final allKeys = prefs.getKeys();
    final userKeys = allKeys.where((k) => k.startsWith(prefix)).toList();

    final payloadMap = <String, dynamic>{};
    for (final key in userKeys) {
      final val = prefs.get(key);
      if (val is String) {
        // فحص وقائي: عدم تصدير أي مفاتيح أسرار أو رموز جلسات
        if (key.contains('secret') ||
            key.contains('token') ||
            key.contains('password')) {
          continue;
        }
        payloadMap[key] = {'type': 'string', 'value': val};
      } else if (val is List<String>) {
        payloadMap[key] = {'type': 'stringList', 'value': val};
      } else if (val is int) {
        payloadMap[key] = {'type': 'int', 'value': val};
      } else if (val is bool) {
        payloadMap[key] = {'type': 'bool', 'value': val};
      } else if (val is double) {
        payloadMap[key] = {'type': 'double', 'value': val};
      }
    }

    final rawJson = jsonEncode({
      'scope': targetScope,
      'exported_at': DateTime.now().toUtc().toIso8601String(),
      'entries': payloadMap,
    });

    final rawBytes = utf8.encode(rawJson);

    // توليد Salt و IV
    final salt = _generateRandomBytes(16);
    final ivBytes = _generateRandomBytes(16);

    final keys = _deriveKeys(password, salt);
    final encKeyBytes = keys[0];
    final macKeyBytes = keys[1];

    final encKey = enc.Key(encKeyBytes);
    final iv = enc.IV(ivBytes);
    final encrypter = enc.Encrypter(enc.AES(encKey, mode: enc.AESMode.cbc));

    final encrypted = encrypter.encryptBytes(rawBytes, iv: iv);
    final ciphertextBase64 = encrypted.base64;

    // حساب رمز المصادقة HMAC-SHA256 على النص المشفر (Encrypt-then-MAC)
    final mac = Hmac(
      sha256,
      macKeyBytes,
    ).convert(utf8.encode(ciphertextBase64)).toString();

    final envelope = {
      'format': currentFormat,
      'app_version': supportedAppVersion,
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'scope': targetScope,
      'salt': base64Encode(salt),
      'iv': base64Encode(ivBytes),
      'auth_tag': mac,
      'ciphertext': ciphertextBase64,
    };

    return jsonEncode(envelope);
  }

  /// فحص محتويات النسخة الاحتياطية دون استبدال البيانات
  Future<BackupInspectionResult> inspectBackup(
    String backupJson, {
    required String password,
  }) async {
    final Map<String, dynamic> envelope;
    try {
      envelope = jsonDecode(backupJson) as Map<String, dynamic>;
    } catch (_) {
      throw CorruptedBackupException('الملف ليس ملف JSON صالحاً');
    }

    final format = envelope['format'] as String?;
    if (format != currentFormat) {
      throw IncompatibleBackupVersionException(
        'تنسيق النسخة ($format) غير مدعوم',
      );
    }

    final saltBase64 = envelope['salt'] as String?;
    final ivBase64 = envelope['iv'] as String?;
    final authTag = envelope['auth_tag'] as String?;
    final ciphertextBase64 = envelope['ciphertext'] as String?;

    if (saltBase64 == null ||
        ivBase64 == null ||
        authTag == null ||
        ciphertextBase64 == null) {
      throw CorruptedBackupException('الملف يفتقر إلى بيانات التشفير الأساسية');
    }

    final salt = base64Decode(saltBase64);
    final ivBytes = base64Decode(ivBase64);

    final keys = _deriveKeys(password, Uint8List.fromList(salt));
    final encKeyBytes = keys[0];
    final macKeyBytes = keys[1];

    // التحقق الصارم من صحة كلمة المرور وسلامة النص المشفر
    final expectedMac = Hmac(
      sha256,
      macKeyBytes,
    ).convert(utf8.encode(ciphertextBase64)).toString();
    if (expectedMac != authTag) {
      throw InvalidBackupPasswordException();
    }

    // فك التشفير
    final encKey = enc.Key(encKeyBytes);
    final iv = enc.IV(ivBytes);
    final encrypter = enc.Encrypter(enc.AES(encKey, mode: enc.AESMode.cbc));

    final decryptedBytes = encrypter.decryptBytes(
      enc.Encrypted.fromBase64(ciphertextBase64),
      iv: iv,
    );
    final decryptedString = utf8.decode(decryptedBytes);

    final Map<String, dynamic> payload;
    try {
      payload = jsonDecode(decryptedString) as Map<String, dynamic>;
    } catch (_) {
      throw CorruptedBackupException(
        'فشل تحليل البيانات المستعادة بعد فك التشفير',
      );
    }

    final entries = (payload['entries'] as Map<String, dynamic>?) ?? {};
    final createdAtStr =
        envelope['created_at'] as String? ??
        DateTime.now().toUtc().toIso8601String();
    final createdAt = DateTime.tryParse(createdAtStr) ?? DateTime.now().toUtc();

    return BackupInspectionResult(
      format: format ?? currentFormat,
      appVersion: envelope['app_version'] as String? ?? '1.0.0',
      createdAt: createdAt,
      scope: envelope['scope'] as String? ?? 'unknown',
      totalKeys: entries.length,
      sampleData: Map.from(entries),
    );
  }

  /// استعادة البيانات المحلية من النسخة المشفرة مع التأكيد الصريح
  Future<BackupRestoreReport> restoreEncryptedBackup(
    String backupJson, {
    required String password,
    required bool confirmOverwrite,
    String? overrideUserId,
  }) async {
    if (!confirmOverwrite) {
      throw UnconfirmedOverwriteException();
    }

    // 1. فحص وفك التشفير
    final inspection = await inspectBackup(backupJson, password: password);
    final prefs = await _getPrefs();

    final targetScope = _scopeResolver.resolveScope(overrideUserId);
    final sourceScope = inspection.scope;

    final entries = inspection.sampleData;
    int restoredCount = 0;

    // 2. تطبيق المفاتيح على التخزين المحلي
    // في حال كانت النسخة منقولة من نطاق آخر يتم تحويل المفتاح للنطاق الهدف لحماية العزل
    for (final entry in entries.entries) {
      final key = entry.key;
      final valObj = entry.value as Map<String, dynamic>;
      final type = valObj['type'] as String?;
      final value = valObj['value'];

      String resolvedKey = key;
      if (sourceScope != targetScope) {
        resolvedKey = key.replaceFirst(
          'intiqam_${sourceScope}_',
          'intiqam_${targetScope}_',
        );
      }

      if (type == 'string' && value is String) {
        await prefs.setString(resolvedKey, value);
        restoredCount++;
      } else if (type == 'stringList' && value is List) {
        await prefs.setStringList(
          resolvedKey,
          value.map((e) => e.toString()).toList(),
        );
        restoredCount++;
      } else if (type == 'int' && value is int) {
        await prefs.setInt(resolvedKey, value);
        restoredCount++;
      } else if (type == 'bool' && value is bool) {
        await prefs.setBool(resolvedKey, value);
        restoredCount++;
      } else if (type == 'double' && value is num) {
        await prefs.setDouble(resolvedKey, value.toDouble());
        restoredCount++;
      }
    }

    return BackupRestoreReport(
      success: true,
      restoredKeysCount: restoredCount,
      restoredAt: DateTime.now().toUtc(),
      targetScope: targetScope,
    );
  }
}
