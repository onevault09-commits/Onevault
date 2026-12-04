import 'dart:io';

import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:material_ui/material_ui.dart';
import 'package:onevault/app.dart';
import 'package:onevault/features/receipts/application/receipt_import.dart';
import 'package:onevault/features/receipts/data/receipt_files.dart';
import 'package:onevault/features/receipts/domain/receipt.dart';

import '../helpers/test_app.dart';
import 'import_flow_test.dart' show FakeOcr, FakePicker, netflixReceipt;

/// Fake platform for the real [PlatformReceiptPicker.recoverLost] mapping.
class FakeImagePickerPlatform extends ImagePickerPlatform {
  Future<LostDataResponse> Function() lost = () async =>
      LostDataResponse.empty();

  @override
  Future<LostDataResponse> getLostData() => lost();
}

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('ov_lost'));
  tearDown(() => tmp.deleteSync(recursive: true));

  File jpeg(String name) =>
      File('${tmp.path}/$name')
        ..writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xE0, ...List.filled(32, 0)]);

  group('PlatformReceiptPicker.recoverLost maps platform responses', () {
    late FakeImagePickerPlatform platform;
    setUp(() {
      platform = FakeImagePickerPlatform();
      ImagePickerPlatform.instance = platform;
    });

    test('empty response means nothing was lost', () async {
      expect(await PlatformReceiptPicker().recoverLost(), isA<NoLostCapture>());
    });

    test('a recovered image is returned as a camera capture', () async {
      final f = jpeg('lost.jpg');
      platform.lost = () async =>
          LostDataResponse(file: XFile(f.path), type: RetrieveType.image);
      final r = await PlatformReceiptPicker().recoverLost();
      expect(r, isA<LostCaptureFound>());
      final picked = (r as LostCaptureFound).picked;
      expect(picked.file.path, f.path);
      expect(picked.source, ReceiptSource.camera);
    });

    test('a multi-file response uses the first file', () async {
      final f = jpeg('a.jpg');
      platform.lost = () async => LostDataResponse(
        files: [XFile(f.path), XFile(jpeg('b.jpg').path)],
        type: RetrieveType.image,
      );
      final r = await PlatformReceiptPicker().recoverLost();
      expect((r as LostCaptureFound).picked.file.path, f.path);
    });

    test('a capture that failed on the platform is reported', () async {
      platform.lost = () async => LostDataResponse(
        exception: PlatformException(code: 'no_available_camera'),
        type: RetrieveType.image,
      );
      expect(
        await PlatformReceiptPicker().recoverLost(),
        isA<LostCaptureError>(),
      );
    });

    test('videos are ignored', () async {
      platform.lost = () async => LostDataResponse(
        file: XFile(jpeg('v.mp4').path),
        type: RetrieveType.video,
      );
      expect(await PlatformReceiptPicker().recoverLost(), isA<NoLostCapture>());
    });

    test(
      'platforms without lost-data support report nothing, not an error',
      () async {
        platform.lost = () async => throw MissingPluginException();
        expect(
          await PlatformReceiptPicker().recoverLost(),
          isA<NoLostCapture>(),
        );
        platform.lost = () async => throw UnimplementedError();
        expect(
          await PlatformReceiptPicker().recoverLost(),
          isA<NoLostCapture>(),
        );
      },
    );

    test('an unexpected failure is reported as an error, not thrown', () async {
      platform.lost = () async => throw StateError('boom');
      expect(
        await PlatformReceiptPicker().recoverLost(),
        isA<LostCaptureError>(),
      );
    });
  });

  group('startup recovery into the review workflow', () {
    Future<(TestBackend, FakePicker)> launch(
      WidgetTester tester, {
      required LostCapture lost,
      bool signedIn = true,
      void Function(TestBackend)? before,
    }) async {
      setViewport(tester, a16Size);
      final b = signedIn
          ? await readyBackend()
          : await testBackend(
              user: MockUser(
                uid: 'u1',
                email: 'u1@example.com',
                isEmailVerified: true,
              ),
            );
      if (!signedIn) await b.seedProfile('u1');
      before?.call(b);
      final picker = FakePicker(tmp)..lost = lost;
      final extra = <Override>[
        receiptPickerProvider.overrideWithValue(picker),
        receiptTextExtractorProvider.overrideWithValue(FakeOcr(netflixReceipt)),
        receiptFilesProvider.overrideWithValue(
          ReceiptFiles(baseDir: () async => tmp),
        ),
      ];
      // Recovery copies the file (real I/O), so run it outside fake async.
      await tester.runAsync(() async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [...b.overrides, ...extra],
            child: const OneVaultApp(),
          ),
        );
        for (var i = 0; i < 30; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 30));
          await tester.pump(const Duration(milliseconds: 50));
        }
      });
      await settle(tester, frames: 20);
      return (b, picker);
    }

    Future<int> count(TestBackend b, String col) async =>
        (await b.firestore.collection('users/u1/$col').get()).docs.length;

    testWidgets('a recovered photo opens the normal review; nothing is saved', (
      tester,
    ) async {
      final (b, picker) = await launch(
        tester,
        lost: LostCaptureFound(
          PickedReceipt(jpeg('lost.jpg'), ReceiptSource.camera),
        ),
      );
      expect(picker.recoverCalls, 1);
      expect(find.text('REVIEW RECEIPT'), findsOneWidget);
      expect(
        find.textContaining('Recovered your last receipt photo'),
        findsOneWidget,
      );
      expect(find.widgetWithText(TextFormField, 'Netflix'), findsOneWidget);
      expect(await count(b, 'receipts'), 0);
      expect(await count(b, 'subscriptions'), 0);
      expect(b.local.getString('lostCaptureHandled'), isNotNull);
    });

    testWidgets('nothing lost: the app starts normally', (tester) async {
      await launch(tester, lost: const NoLostCapture());
      expect(find.text('HOME'), findsOneWidget);
      expect(find.text('REVIEW RECEIPT'), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('a platform error is reported without opening the review', (
      tester,
    ) async {
      await launch(
        tester,
        lost: const LostCaptureError('Your last photo could not be recovered.'),
      );
      expect(
        find.text('Your last photo could not be recovered.'),
        findsOneWidget,
      );
      expect(find.text('REVIEW RECEIPT'), findsNothing);
      expect(find.text('HOME'), findsOneWidget);
    });

    testWidgets('an unsupported recovered file is rejected safely', (
      tester,
    ) async {
      final bad = File('${tmp.path}/lost.jpg')
        ..writeAsStringSync('not really an image');
      final (b, _) = await launch(
        tester,
        lost: LostCaptureFound(PickedReceipt(bad, ReceiptSource.camera)),
      );
      expect(find.textContaining('could not be used'), findsOneWidget);
      expect(find.textContaining('Unsupported file'), findsOneWidget);
      expect(find.text('REVIEW RECEIPT'), findsNothing);
      expect(await count(b, 'receipts'), 0);
      final stored = Directory('${tmp.path}/${ReceiptFiles.folder}');
      expect(stored.existsSync() ? stored.listSync() : const [], isEmpty);
    });

    testWidgets('the same lost photo is never offered twice', (tester) async {
      final f = jpeg('lost.jpg');
      final stat = f.statSync();
      await launch(
        tester,
        lost: LostCaptureFound(PickedReceipt(f, ReceiptSource.camera)),
        before: (b) => b.local.setString(
          'lostCaptureHandled',
          '${f.path}|${stat.size}|${stat.modified.millisecondsSinceEpoch}',
        ),
      );
      expect(find.text('REVIEW RECEIPT'), findsNothing);
      expect(find.text('HOME'), findsOneWidget);
    });

    testWidgets(
      'a photo lost while signed out is discarded, not shown to the next user',
      (tester) async {
        final (b, picker) = await launch(
          tester,
          signedIn: false,
          lost: LostCaptureFound(
            PickedReceipt(jpeg('lost.jpg'), ReceiptSource.camera),
          ),
        );
        expect(picker.recoverCalls, 1);
        expect(find.text('Sign in with email'), findsOneWidget);
        // Someone signs in afterwards: the photo must not appear.
        await tester.tap(find.text('Sign in with email'));
        await settle(tester);
        await tester.enterText(
          find.byKey(const Key('login-email')),
          'u1@example.com',
        );
        await tester.enterText(
          find.descendant(
            of: find.byKey(const Key('login-password')),
            matching: find.byType(EditableText),
          ),
          'goodpass1',
        );
        await tester.tap(find.byKey(const Key('login-submit')));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 300)),
        );
        await settle(tester, frames: 40);
        expect(find.text('REVIEW RECEIPT'), findsNothing);
        expect(picker.recoverCalls, 1); // checked once per launch only
        expect(await count(b, 'receipts'), 0);
      },
    );

    testWidgets('normal camera capture still works after a recovery', (
      tester,
    ) async {
      final (_, picker) = await launch(
        tester,
        lost: LostCaptureFound(
          PickedReceipt(jpeg('lost.jpg'), ReceiptSource.camera),
        ),
      );
      expect(find.text('REVIEW RECEIPT'), findsOneWidget);
      // Leave the recovered review without saving.
      await tester.pageBack();
      await settle(tester);
      await tester.runAsync(() async {
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Discard'),
          ),
        );
        for (var i = 0; i < 10; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 30));
          await tester.pump(const Duration(milliseconds: 50));
        }
      });
      await settle(tester);
      expect(find.text('REVIEW RECEIPT'), findsNothing);
      // A fresh capture goes through the same flow.
      await tester.tap(find.byKey(const Key('nav-add')));
      await settle(tester);
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('add-camera')));
        for (var i = 0; i < 20; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          await tester.pump();
        }
      });
      await settle(tester, frames: 20);
      expect(find.text('REVIEW RECEIPT'), findsOneWidget);
      expect(picker.calls, 1);
      expect(picker.recoverCalls, 1);
    });
  });
}
