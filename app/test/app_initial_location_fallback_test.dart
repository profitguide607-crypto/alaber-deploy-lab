import 'package:flutter_test/flutter_test.dart';
import 'package:app/app/startup_location_policy.dart';

void main() {
  group('resolveInitialLocationFor (cold deep-link recovery)', () {
    // Regression for the live Render defect: a cold load of /#/register lost
    // its hash fragment before the router read it (engine history setup),
    // so the user was dropped on /sign-in and registration was unreachable
    // from a bookmarked/direct link. alaber_startup.js now persists the
    // fragment in sessionStorage and the router recovers it exactly once.
    test('recovers a stripped #/register hash from the startup store', () {
      expect(
        resolveInitialLocationFor(
          isWeb: true,
          fragment: '',
          storedHash: '#/register',
        ),
        '/register',
      );
    });

    test('recovers a deep link with a query string', () {
      expect(
        resolveInitialLocationFor(
          isWeb: true,
          fragment: '',
          storedHash: '#/admin/accounts-hub?companyId=c1',
        ),
        '/admin/accounts-hub?companyId=c1',
      );
    });

    test('prefers the live browser fragment when present', () {
      expect(
        resolveInitialLocationFor(
          isWeb: true,
          fragment: '/register',
          storedHash: '#/account',
        ),
        '/register',
      );
    });

    test('keeps excluded paths excluded even when stored', () {
      for (final stored in [
        '#/sign-in',
        '#/loading',
        '#/change-password',
        '#/',
        '#',
        '',
        'register',
        null,
      ]) {
        expect(
          resolveInitialLocationFor(
            isWeb: true,
            fragment: '',
            storedHash: stored,
          ),
          '/loading',
          reason: 'stored=$stored must fall back to /loading',
        );
      }
    });

    test('never uses the store outside the web build', () {
      expect(
        resolveInitialLocationFor(
          isWeb: false,
          fragment: '',
          storedHash: '#/register',
        ),
        '/loading',
      );
    });
  });
}
