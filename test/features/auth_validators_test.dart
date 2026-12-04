import 'package:flutter_test/flutter_test.dart';
import 'package:onevault/features/authentication/presentation/auth_scaffold.dart';

void main() {
  test('email validation', () {
    expect(AuthValidators.email(''), isNotNull);
    expect(AuthValidators.email('nope'), isNotNull);
    expect(AuthValidators.email('a@b'), isNotNull);
    expect(AuthValidators.email('user@example.com'), isNull);
    expect(AuthValidators.email('  user@example.com '), isNull);
  });

  test('new password policy', () {
    expect(AuthValidators.newPassword('short1'), isNotNull);
    expect(AuthValidators.newPassword('longpassword'), isNotNull);
    expect(AuthValidators.newPassword('12345678'), isNotNull);
    expect(AuthValidators.newPassword('goodpass1'), isNull);
  });

  test('name validation', () {
    expect(AuthValidators.name(' '), isNotNull);
    expect(AuthValidators.name('x' * 81), isNotNull);
    expect(AuthValidators.name('Qasim'), isNull);
  });
}
