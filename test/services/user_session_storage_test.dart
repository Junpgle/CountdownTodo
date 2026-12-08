import 'dart:convert';

import 'package:countdown_todo/services/api_service.dart';
import 'package:countdown_todo/services/secure_storage_service.dart';
import 'package:countdown_todo/services/storage/user_session_storage.dart';
import 'package:countdown_todo/storage_service.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({});
    await SecureStorageService.delete(StorageService.keyAuthToken);
  });

  test('切换活动会话时同时更新认证令牌和用户 ID', () {
    final previousToken = ApiService.getToken();
    final previousUserId = ApiService.currentUserId;
    addTearDown(() {
      ApiService.setToken(previousToken ?? '');
      ApiService.currentUserId = previousUserId;
    });

    ApiService.currentUserId = 15;
    ApiService.setToken('old-server-token');
    ApiService.setSession(token: 'new-server-token', userId: 42);

    expect(ApiService.getToken(), 'new-server-token');
    expect(ApiService.currentUserId, 42);
  });

  test('restores the authenticated user id after a cold start', () async {
    SharedPreferences.setMockInitialValues({
      'current_login_user': 'alice',
      'auth_session_token': 'token',
      'current_user_id': 42,
    });
    ApiService.currentUserId = 0;
    ApiService.setToken('');

    expect(await UserSessionStorage.getLoginSession(), 'alice');
    expect(ApiService.getToken(), 'token');
    expect(ApiService.currentUserId, 42);
  });

  test(
    'does not restore an orphaned user id without an active session',
    () async {
      SharedPreferences.setMockInitialValues({
        'auth_session_token': 'stale-token',
        'current_user_id': 42,
      });
      ApiService.currentUserId = 99;

      expect(await UserSessionStorage.getLoginSession(), isNull);
      expect(ApiService.currentUserId, 0);
    },
  );

  test('clearLoginSession clears identity and auth state together', () async {
    SharedPreferences.setMockInitialValues({
      'current_login_user': 'alice',
      'auth_session_token': 'token',
      'current_user_id': 42,
      'last_screen_time_sync_alice': 123,
    });
    ApiService.currentUserId = 42;
    ApiService.setToken('token');

    await UserSessionStorage.clearLoginSession();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('current_login_user'), isNull);
    expect(prefs.getString('auth_session_token'), isNull);
    expect(prefs.getInt('current_user_id'), isNull);
    expect(prefs.getInt('last_screen_time_sync_alice'), isNull);
    expect(ApiService.getToken(), isEmpty);
    expect(ApiService.currentUserId, 0);
  });

  test(
    'preserves an existing device id while recording install ownership',
    () async {
      SharedPreferences.setMockInitialValues({
        'app_device_uuid_alice': 'device-a',
        'current_login_user': 'alice',
      });
      UserSessionStorage.installationIdProviderOverride = () async =>
          'install-a';
      addTearDown(
        () => UserSessionStorage.installationIdProviderOverride = null,
      );

      expect(await UserSessionStorage.getDeviceIdForUser('alice'), 'device-a');

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('app_device_install_id_alice'), 'install-a');
    },
  );

  test(
    'rotates a restored device id once when its install owner changes',
    () async {
      SharedPreferences.setMockInitialValues({
        'app_device_uuid_alice': 'device-a',
        'app_device_install_id_alice': 'install-a',
        'current_login_user': 'alice',
      });
      UserSessionStorage.installationIdProviderOverride = () async =>
          'install-b';
      addTearDown(
        () => UserSessionStorage.installationIdProviderOverride = null,
      );

      final ids = await Future.wait([
        UserSessionStorage.getDeviceIdForUser('alice'),
        UserSessionStorage.getDeviceIdForUser('alice'),
      ]);
      final prefs = await SharedPreferences.getInstance();

      expect(ids.first, isNot('device-a'));
      expect(ids.last, ids.first);
      expect(prefs.getString('app_device_uuid_alice'), ids.first);
      expect(prefs.getString('app_device_install_id_alice'), 'install-b');
    },
  );

  test(
    'legacy semester date is migrated once and not exposed to another account',
    () async {
      SharedPreferences.setMockInitialValues({
        'current_login_user': 'alice',
        'semester_start_date': '2026-09-07T00:00:00.000',
      });

      final start = await StorageService.getSemesterStart();

      final prefs = await SharedPreferences.getInstance();
      expect(start, DateTime(2026, 9, 7));
      expect(prefs.getString('semester_start_date_alice'), isNotNull);
      expect(prefs.getString('semester_start_date'), isNull);

      await prefs.setString('current_login_user', 'bob');
      expect(await StorageService.getSemesterStart(), isNull);
    },
  );

  test('captured session becomes invalid after an account switch', () async {
    SharedPreferences.setMockInitialValues({
      'current_login_user': 'alice',
      'current_user_id': 42,
    });

    final snapshot = await UserSessionStorage.captureSession('alice');
    expect(snapshot, isNotNull);
    expect(await UserSessionStorage.isCurrentSession(snapshot!), isTrue);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('current_login_user', 'bob');
    await prefs.setInt('current_user_id', 43);

    expect(await UserSessionStorage.isCurrentSession(snapshot), isFalse);
    await expectLater(
      UserSessionStorage.ensureCurrentSession(snapshot),
      throwsA(isA<StateError>()),
    );
  });

  test('saveLoginSession stores auth token in secure storage without plaintext prefs', () async {
    SharedPreferences.setMockInitialValues({
      StorageService.keyAuthToken: 'legacy-token',
    });
    await UserSessionStorage.saveLoginSession('alice', token: 'secure-token');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(StorageService.keyAuthToken), isNull);
    expect(
      await SecureStorageService.read(StorageService.keyAuthToken),
      'secure-token',
    );
    expect(ApiService.getToken(), 'secure-token');
  });

  test('restoreAuthToken migrates legacy SharedPreferences token into secure storage', () async {
    SharedPreferences.setMockInitialValues({
      'current_login_user': 'alice',
      StorageService.keyAuthToken: 'legacy-token',
      'current_user_id': 7,
    });

    final restored = await UserSessionStorage.restoreAuthToken();
    final prefs = await SharedPreferences.getInstance();

    expect(restored, 'legacy-token');
    expect(ApiService.getToken(), 'legacy-token');
    expect(
      await SecureStorageService.read(StorageService.keyAuthToken),
      'legacy-token',
    );
    expect(prefs.getString(StorageService.keyAuthToken), isNull);
  });

  test('register hashes local passwords with salt and login upgrades legacy plaintext', () async {
    SharedPreferences.setMockInitialValues({});
    expect(await UserSessionStorage.register('alice', 'secret-pass'), isTrue);

    final prefs = await SharedPreferences.getInstance();
    final usersAfterRegister =
        jsonDecode(prefs.getString('users_data')!) as Map<String, dynamic>;
    final aliceStored = usersAfterRegister['alice'] as String;
    expect(aliceStored, startsWith('sha256\$'));
    expect(aliceStored, isNot(contains('secret-pass')));

    expect(await UserSessionStorage.login('alice', 'wrong-pass'), isFalse);
    expect(await UserSessionStorage.login('alice', 'secret-pass'), isTrue);

    // Legacy plaintext record is verified once and upgraded to salted hash.
    await prefs.setString(
      'users_data',
      jsonEncode({'legacy': 'old-plaintext'}),
    );
    expect(await UserSessionStorage.login('legacy', 'old-plaintext'), isTrue);
    final upgradedUsers =
        jsonDecode(prefs.getString('users_data')!) as Map<String, dynamic>;
    final upgradedStored = upgradedUsers['legacy'] as String;
    expect(upgradedStored, startsWith('sha256\$'));
    expect(upgradedStored, isNot('old-plaintext'));
    expect(await UserSessionStorage.login('legacy', 'old-plaintext'), isTrue);
  });
}
