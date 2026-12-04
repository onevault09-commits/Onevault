import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:onevault/core/errors/app_exception.dart';
import 'package:onevault/features/settings/data/profile_repository.dart';
import 'package:onevault/features/settings/domain/user_profile.dart';

void main() {
  late FakeFirebaseFirestore db;
  late ProfileRepository repo;
  final user = MockUser(
    uid: 'u1',
    email: 'u1@example.com',
    displayName: 'Test User',
    isEmailVerified: true,
  );

  setUp(() {
    db = FakeFirebaseFirestore();
    repo = ProfileRepository(db);
  });

  test('creates the profile once with defaults', () async {
    expect(await repo.ensureProfile(user), isTrue);
    final snap = await db.doc('users/u1').get();
    final data = snap.data()!;
    expect(data['currencyPreference'], 'PKR');
    expect(data['reminderLeadDays'], 3);
    expect(data['aiEnabled'], false);
    expect(data['onboardingCompleted'], false);
    expect(data['email'], 'u1@example.com');
    expect(data.keys.toSet().difference(UserProfile.fields), isEmpty);
  });

  test('normal login never overwrites existing preferences', () async {
    await repo.ensureProfile(user);
    await repo.updatePreferences('u1', {
      'currencyPreference': 'USD',
      'reminderLeadDays': 7,
      'aiEnabled': true,
      'onboardingCompleted': true,
    });
    expect(await repo.ensureProfile(user), isFalse);
    final p = await repo.watch('u1').first;
    expect(p!.currencyPreference, 'USD');
    expect(p.reminderLeadDays, 7);
    expect(p.aiEnabled, isTrue);
    expect(p.onboardingCompleted, isTrue);
  });

  test('rejects identity fields in preference updates', () async {
    await repo.ensureProfile(user);
    expect(
      () => repo.updatePreferences('u1', {'uid': 'other'}),
      throwsA(isA<AppException>()),
    );
    expect(
      () => repo.updatePreferences('u1', {'isAdmin': true}),
      throwsA(isA<AppException>()),
    );
  });

  test('initials', () {
    const p = UserProfile(uid: 'x', displayName: 'Qasim Zahid', email: '');
    expect(p.initials, 'QZ');
    const q = UserProfile(uid: 'x', displayName: '', email: 'jane.doe@x.com');
    expect(q.initials, 'JD');
  });
}
