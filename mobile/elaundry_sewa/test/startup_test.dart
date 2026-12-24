import 'dart:async';

import 'package:elaundry_sewa/state.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets("with a saved sign-in and no answer from the server, start-up says it can't reach it after eight seconds", (tester) async {
    FlutterSecureStorage.setMockInitialValues({'token': 'saved'});
    final silent = MockClient((_) => Completer<http.Response>().future);
    await http.runWithClient(() async {
      unawaited(session.restore());
      await tester.pump(const Duration(seconds: 7));
      expect(session.loading, isTrue, reason: 'still waiting for the server');
      await tester.pump(const Duration(seconds: 2));
      expect(session.loading, isFalse);
      expect(session.startupError, "Can't reach eLaundrySewa. Check your internet connection.");
      // The settings request, which nothing waits for, gives up at the usual twenty seconds.
      await tester.pump(const Duration(seconds: 12));
    }, () => silent);
  });
}
