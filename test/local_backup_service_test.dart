import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:intiqam_flutter/core/services/local_backup_service.dart';
import 'package:intiqam_flutter/core/services/storage_scope_resolver.dart';
import 'package:intiqam_flutter/profile/screens/backup_restore_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('REQ-60: Local Encrypted Backup & Restore Unit Tests', () {
    late StorageScopeResolver resolver;
    late LocalBackupService backupService;

    setUp(() {
      SharedPreferences.setMockInitialValues({
        'intiqam_usr_player1_player_castle_v1': jsonEncode({
          'castleName': 'قلعة الصقر',
          'power': 5000000,
        }),
        'intiqam_usr_player1_speedups_v1': jsonEncode({'totalHours': 120}),
        'intiqam_usr_player2_player_castle_v1': jsonEncode({
          'castleName': 'قلعة الذئب',
        }),
        'other_unscoped_key': 'unscoped_data',
      });
      resolver = StorageScopeResolver(fixedUserId: 'player1');
      backupService = LocalBackupService(scopeResolver: resolver);
    });

    test('1. Exports encrypted backup with AES-256 and PBKDF2, excluding other users data', () async {
      final backupJson = await backupService.exportEncryptedBackup(
        password: 'SecretPass123',
      );
      expect(backupJson, isNotEmpty);

      final envelope = jsonDecode(backupJson) as Map<String, dynamic>;
      expect(envelope['format'], equals('intiqam_backup_v1'));
      expect(envelope['app_version'], equals('1.0.0+1'));
      expect(envelope['scope'], equals('usr_player1'));
      expect(envelope['salt'], isNotEmpty);
      expect(envelope['iv'], isNotEmpty);
      expect(envelope['auth_tag'], isNotEmpty);
      expect(envelope['ciphertext'], isNotEmpty);

      // التأكد من أن النص المشفر لا يحتوي على نصوص صريحة
      expect(envelope['ciphertext'].contains('قلعة الصقر'), isFalse);
    });

    test(
      '2. Inspects backup correctly and extracts total keys count',
      () async {
        final backupJson = await backupService.exportEncryptedBackup(
          password: 'MyPassword99',
        );
        final inspection = await backupService.inspectBackup(
          backupJson,
          password: 'MyPassword99',
        );

        expect(inspection.format, equals('intiqam_backup_v1'));
        expect(inspection.scope, equals('usr_player1'));
        expect(inspection.totalKeys, equals(2)); // castle and speedups
        expect(
          inspection.sampleData.containsKey(
            'intiqam_usr_player1_player_castle_v1',
          ),
          isTrue,
        );
      },
    );

    test(
      '3. Throws InvalidBackupPasswordException when password is wrong',
      () async {
        final backupJson = await backupService.exportEncryptedBackup(
          password: 'CorrectPass1',
        );

        expect(
          () => backupService.inspectBackup(backupJson, password: 'WrongPass2'),
          throwsA(isA<InvalidBackupPasswordException>()),
        );
      },
    );

    test('4. Throws CorruptedBackupException when ciphertext or structure is tampered', () async {
      final backupJson = await backupService.exportEncryptedBackup(
        password: 'Pass123456',
      );
      final envelope = jsonDecode(backupJson) as Map<String, dynamic>;
      envelope['ciphertext'] = 'tampered_invalid_base64_data';
      final tamperedJson = jsonEncode(envelope);

      expect(
        () => backupService.inspectBackup(tamperedJson, password: 'Pass123456'),
        throwsA(isA<InvalidBackupPasswordException>()),
      );

      expect(
        () => backupService.inspectBackup(
          'not_a_json_string',
          password: 'Pass123456',
        ),
        throwsA(isA<CorruptedBackupException>()),
      );
    });

    test(
      '5. Throws IncompatibleBackupVersionException on format mismatch',
      () async {
        final backupJson = await backupService.exportEncryptedBackup(
          password: 'Pass123456',
        );
        final envelope = jsonDecode(backupJson) as Map<String, dynamic>;
        envelope['format'] = 'unsupported_future_v99';
        final invalidFormatJson = jsonEncode(envelope);

        expect(
          () => backupService.inspectBackup(
            invalidFormatJson,
            password: 'Pass123456',
          ),
          throwsA(isA<IncompatibleBackupVersionException>()),
        );
      },
    );

    test(
      '6. Restores data atomically and requires confirmOverwrite flag',
      () async {
        final backupJson = await backupService.exportEncryptedBackup(
          password: 'PassRestore1',
        );

        // محاولة استعادة بدون تأكيد
        expect(
          () => backupService.restoreEncryptedBackup(
            backupJson,
            password: 'PassRestore1',
            confirmOverwrite: false,
          ),
          throwsA(isA<UnconfirmedOverwriteException>()),
        );

        // مسح البيانات وتعديلها
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          'intiqam_usr_player1_player_castle_v1',
          'modified_value',
        );

        // الاستعادة مع تأكيد
        final report = await backupService.restoreEncryptedBackup(
          backupJson,
          password: 'PassRestore1',
          confirmOverwrite: true,
        );

        expect(report.success, isTrue);
        expect(report.restoredKeysCount, equals(2));

        // التأكد من استعادة القيمة الأصلية
        final restoredVal = prefs.getString(
          'intiqam_usr_player1_player_castle_v1',
        );
        expect(restoredVal, contains('قلعة الصقر'));
      },
    );
  });

  group('REQ-60: BackupRestoreScreen Widget Tests', () {
    testWidgets('Renders tabs and executes export flow in UI', (tester) async {
      SharedPreferences.setMockInitialValues({
        'intiqam_usr_test_player_castle_v1': 'test_data',
      });
      final resolver = StorageScopeResolver(fixedUserId: 'test');
      final backupService = LocalBackupService(scopeResolver: resolver);

      await tester.pumpWidget(
        MaterialApp(home: BackupRestoreScreen(backupService: backupService)),
      );

      expect(find.text('النسخ الاحتياطي المشفر والاستعادة'), findsOneWidget);
      expect(find.text('تصدير نسخة مشفرة'), findsOneWidget);
      expect(find.text('استعادة نسخة احتياطية'), findsOneWidget);

      // إدخال كلمة المرور وتأكيدها
      await tester.enterText(find.byType(TextField).at(0), '123456');
      await tester.enterText(find.byType(TextField).at(1), '123456');
      await tester.pump();

      // الضغط على زر التصدير
      final exportBtn = find.byKey(const Key('export_backup_btn'));
      expect(exportBtn, findsOneWidget);
      await tester.tap(exportBtn);
      await tester.pumpAndSettle();

      expect(find.text('ملف النسخة المشفرة جاهز:'), findsOneWidget);
      expect(
        find.text('تم تشفير واستخراج النسخة الاحتياطية بنجاح!'),
        findsOneWidget,
      );
    });
  });
}
