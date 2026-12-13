import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:not_waiting/main.dart';
import 'package:not_waiting/models/agent_voice.dart';
import 'package:not_waiting/screens/launch_gate.dart';
import 'package:not_waiting/screens/welcome_screen.dart';
import 'package:not_waiting/screens/test_call_screen.dart';
import 'package:not_waiting/screens/home_screen.dart';
import 'package:not_waiting/models/call_config.dart';
import 'package:not_waiting/services/storage_service.dart';
import 'package:not_waiting/services/voice_storage_service.dart';
import 'package:provider/provider.dart';
import 'package:not_waiting/services/agent_selection_store.dart';
import 'package:not_waiting/services/api_service.dart';
import 'package:not_waiting/services/phone_number.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:not_waiting/services/sample_player.dart';
import 'package:not_waiting/services/secure_local_store.dart';
import 'package:not_waiting/theme/app_theme.dart';

class FakeSecure implements SecureKeyValueBackend {
  final Map<String, String> data = {};
  bool failReads = false;

  @override
  Future<String?> read(String key) async {
    if (failReads) throw Exception('KeyringLocked');
    return data[key];
  }

  @override
  Future<void> write(String key, String value) async => data[key] = value;

  @override
  Future<void> delete(String key) async => data.remove(key);

  @override
  Future<Map<String, String>> readAll() async {
    if (failReads) throw Exception('KeyringLocked');
    return Map.of(data);
  }
}

class FakeLegacy implements LegacyKeyValueBackend {
  final Map<String, Object> data = {};

  @override
  Future<List<String>?> getStringList(String key) async {
    final v = data[key];
    return v is List<String> ? List.of(v) : null;
  }

  @override
  Future<String?> getString(String key) async {
    final v = data[key];
    return v is String ? v : null;
  }

  @override
  Future<void> remove(String key) async => data.remove(key);

  @override
  Future<bool> containsKey(String key) async => data.containsKey(key);
}

class FakePlayer implements SamplePlayer {
  final List<String> played = [];
  int stops = 0;
  final _complete = StreamController<void>.broadcast();

  @override
  Future<void> play(String assetPath) async => played.add(assetPath);

  @override
  Future<void> stop() async => stops++;

  @override
  Stream<void> get onComplete => _complete.stream;

  @override
  Future<void> dispose() async => _complete.close();

  void finish() => _complete.add(null);
}

void main() {
  late FakeSecure secure;
  late FakeLegacy legacy;
  late SecureLocalStore store;

  setUp(() {
    secure = FakeSecure();
    legacy = FakeLegacy();
    store = SecureLocalStore(secure: secure, legacy: legacy);
  });

  Widget app() => MaterialApp(
        theme: AppTheme.light(),
        home: LaunchGate(
          alwaysStartOnHome: false, // test the normal welcome flow
          store: store,
          homeBuilder: (_) => const Scaffold(key: ValueKey('fake-home')),
        ),
      );

  group('hasAnyData', () {
    test('false when nothing is stored', () async {
      expect(await store.hasAnyData(), isFalse);
    });

    test('true when secure storage has a saved value', () async {
      secure.data['saved_tasks'] = '[{"id":"1"}]';
      expect(await store.hasAnyData(), isTrue);
    });

    test('true for a key that is not in knownKeys', () async {
      secure.data['future_key'] = 'something';
      expect(await store.hasAnyData(), isTrue);
    });

    test('false when only empty values are stored', () async {
      secure.data['saved_tasks'] = '[]';
      secure.data['monitor_phone'] = '';
      expect(await store.hasAnyData(), isFalse);
    });

    test('true when old plain-text data is still waiting to migrate', () async {
      legacy.data['voice_profiles'] = ['{"id":"v"}'];
      expect(await store.hasAnyData(), isTrue);
    });

    test('throws when secure storage cannot be read', () async {
      secure.failReads = true;
      expect(store.hasAnyData(), throwsA(isA<SecureStorageException>()));
    });
  });

  group('launch decision', () {
    testWidgets('shows loading, then Welcome when nothing is saved',
        (tester) async {
      await tester.pumpWidget(app());
      expect(find.byKey(const ValueKey('launch-loading')), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(find.text('Welcome'), findsWidgets);
      expect(find.text('Pick an agent:'), findsWidgets);
      for (final v in kAgentVoices) {
        await tester.scrollUntilVisible(find.text(v.name), 100);
        expect(find.text(v.name), findsOneWidget);
      }
      expect(find.byKey(const ValueKey('fake-home')), findsNothing);
    });

    testWidgets('shows the home screen when something is saved',
        (tester) async {
      secure.data['saved_tasks'] = '[{"id":"1"}]';
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('fake-home')), findsOneWidget);
      expect(find.byType(WelcomeScreen), findsNothing);
    });

    testWidgets('shows the secure storage error with retry on failure',
        (tester) async {
      secure.failReads = true;
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(find.text('Secure storage unavailable'), findsOneWidget);
      secure.failReads = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.byType(WelcomeScreen), findsOneWidget);
    });

    testWidgets('dev flag: always opens on the dashboard', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: LaunchGate(
          alwaysStartOnHome: true,
          store: store,
          homeBuilder: (_) => const Scaffold(key: ValueKey('fake-home')),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('fake-home')), findsOneWidget);
      expect(find.byType(WelcomeScreen), findsNothing);
    });

    testWidgets('dev flag: dashboard even if secure storage fails',
        (tester) async {
      secure.failReads = true;
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: LaunchGate(
          alwaysStartOnHome: true,
          store: store,
          homeBuilder: (_) => const Scaffold(key: ValueKey('fake-home')),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('fake-home')), findsOneWidget);
    });

    testWidgets('the real app starts at the launch gate', (tester) async {
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => CallConfig()),
          ChangeNotifierProvider(create: (_) => StorageService()),
          ChangeNotifierProvider(create: (_) => VoiceStorageService()),
        ],
        child: const NotWaitingApp(),
      ));
      expect(find.byType(LaunchGate), findsOneWidget);
      await tester.pumpAndSettle();
      if (kDevAlwaysStartOnHome) {
        expect(find.byType(HomeScreen), findsOneWidget);
      }
    });
  });

  group('welcome screen', () {
    testWidgets('play toggles, only one sample plays, tapping selects',
        (tester) async {
      final player = FakePlayer();
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: WelcomeScreen(playerFactory: () => player),
      ));
      await tester.pumpAndSettle(); // let the entrance animation finish

      final first = kAgentVoices[0];
      final second = kAgentVoices[1];
      final playFirst = find.byKey(ValueKey('agent-play-${first.id}'));
      final playSecond = find.byKey(ValueKey('agent-play-${second.id}'));

      await tester.tap(playFirst);
      await tester.pump();
      expect(player.played, [first.sampleAsset]);
      expect(find.byTooltip('Stop ${first.name} sample'), findsOneWidget);

      // Starting another sample switches over.
      await tester.tap(playSecond);
      await tester.pump();
      expect(player.played, [first.sampleAsset, second.sampleAsset]);
      expect(find.byTooltip('Stop ${first.name} sample'), findsNothing);
      expect(find.byTooltip('Stop ${second.name} sample'), findsOneWidget);

      // Tapping the playing one stops it.
      await tester.tap(playSecond);
      await tester.pump();
      expect(player.played.length, 2);
      expect(find.byTooltip('Stop ${second.name} sample'), findsNothing);

      // Playing does not select.
      expect(find.byIcon(Icons.check_circle_rounded), findsNothing);

      await tester.tap(find.byKey(ValueKey('agent-card-${first.id}')));
      await tester.pump();
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);

      // Sample finishing on its own clears the playing state.
      await tester.tap(playFirst);
      await tester.pump();
      expect(find.byTooltip('Stop ${first.name} sample'), findsOneWidget);
      player.finish();
      await tester.pump();
      await tester.pump();
      expect(find.byTooltip('Stop ${first.name} sample'), findsNothing);

      // Nothing written to storage.
      expect(secure.data, isEmpty);
    });

    String typed(WidgetTester tester, String headingKey) {
      final t = tester.widget<Text>(find.descendant(
        of: find.byKey(ValueKey(headingKey)),
        matching: find.byKey(const ValueKey('typed-visible')),
      ));
      return t.textSpan!.toPlainText().replaceAll('\uFFFC', '');
    }

    Future<void> scrollToCard(WidgetTester tester, String id) =>
        tester.scrollUntilVisible(
          find.byKey(ValueKey('agent-entrance-$id')),
          100,
          scrollable: find.byType(Scrollable).first,
        );

    double cardOpacity(WidgetTester tester, String id) {
      final o = tester.widget<Opacity>(find
          .descendant(
            of: find.byKey(ValueKey('agent-entrance-$id')),
            matching: find.byType(Opacity),
          )
          .first);
      return o.opacity;
    }

    testWidgets('headings type out, then cards appear one after another',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: const WelcomeScreen(),
      ));
      await tester.pump();
      expect(typed(tester, 'typed-welcome'), isEmpty);
      expect(typed(tester, 'typed-pick'), isEmpty);

      // Mid-way through "Welcome": partially typed, second heading not yet.
      await tester.pump(const Duration(milliseconds: 450));
      final partial = typed(tester, 'typed-welcome');
      expect(partial, isNotEmpty);
      expect(partial.length, lessThan('Welcome'.length));
      expect('Welcome'.startsWith(partial), isTrue);
      expect(typed(tester, 'typed-pick'), isEmpty);

      // "Welcome" finished before "Pick an agent:" starts.
      await tester.pump(const Duration(milliseconds: 350));
      expect(typed(tester, 'typed-welcome'), 'Welcome');
      expect(typed(tester, 'typed-pick'), isEmpty);

      // Headings done, cards not started yet.
      await tester.pump(const Duration(milliseconds: 500));
      expect(typed(tester, 'typed-pick'), 'Pick an agent:');
      for (final v in kAgentVoices) {
        await scrollToCard(tester, v.id);
        expect(cardOpacity(tester, v.id), 0);
      }
      await tester.drag(find.byType(ListView), const Offset(0, 2000));
      await tester.pump();

      // First card starts before the second.
      await tester.pump(const Duration(milliseconds: 230));
      expect(cardOpacity(tester, kAgentVoices[0].id), greaterThan(0));
      expect(cardOpacity(tester, kAgentVoices[1].id), 0);

      await tester.pumpAndSettle();
      expect(typed(tester, 'typed-welcome'), 'Welcome');
      expect(typed(tester, 'typed-pick'), 'Pick an agent:');
      for (final v in kAgentVoices) {
        await tester.scrollUntilVisible(find.text(v.name), 100);
        expect(cardOpacity(tester, v.id), 1);
      }
      await tester.pumpAndSettle(); // finish any scroll animation
      // Cursor is gone once typing is done; nothing keeps animating.
      expect(tester.binding.transientCallbackCount, 0);
    });

    testWidgets('cards ignore taps until they have appeared', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: const WelcomeScreen(),
      ));
      final first = kAgentVoices[0];
      await tester.tap(find.byKey(ValueKey('agent-card-${first.id}')),
          warnIfMissed: false);
      await tester.pump();
      expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('agent-card-${first.id}')));
      await tester.pump();
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    });

    testWidgets('reduced motion shows everything immediately', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: const WelcomeScreen(),
      ));
      await tester.pump();
      expect(typed(tester, 'typed-welcome'), 'Welcome');
      expect(typed(tester, 'typed-pick'), 'Pick an agent:');
      for (final v in kAgentVoices) {
        await tester.scrollUntilVisible(
            find.byKey(ValueKey('agent-entrance-${v.id}')), 100,
            scrollable: find.byType(Scrollable).first);
        expect(cardOpacity(tester, v.id), 1);
      }
      await tester.pumpAndSettle(); // finish any scroll animation
      expect(tester.binding.transientCallbackCount, 0);
    });
  });

  group('select agent', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    testWidgets(
        'Select saves the agent to shared_preferences and opens mission',
        (tester) async {
      final player = FakePlayer();
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: WelcomeScreen(playerFactory: () => player),
      ));
      await tester.pumpAndSettle();

      final second = kAgentVoices[1];
      // Start a sample so we can check it is stopped on navigation.
      await tester.tap(find.byKey(ValueKey('agent-play-${second.id}')));
      await tester.pump();
      final stopsBefore = player.stops;

      final select = find.byKey(ValueKey('agent-select-${second.id}'));
      await tester.scrollUntilVisible(select, 100);
      expect(find.text('Select'), findsWidgets);
      await tester.tap(select);
      await tester.pumpAndSettle();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(AgentSelectionStore.key), second.id);
      expect(AgentSelectionStore.key, isNot('selected_voice_id'));
      expect(find.byType(TestCallScreen), findsOneWidget);
      expect(find.byType(BackButton), findsOneWidget);
      expect(player.stops, greaterThan(stopsBefore));
      expect(find.textContaining('${second.name} is going to give you a call!'),
          findsWidgets);
      // Nothing written to secure storage.
      expect(secure.data, isEmpty);

      // Back returns to the welcome screen.
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(WelcomeScreen), findsOneWidget);
      expect(find.byType(TestCallScreen), findsNothing);
    });

    test('saving the agent does not change the launch decision', () async {
      await const AgentSelectionStore().save(kAgentVoices[0].id);
      expect(await store.hasAnyData(), isFalse);
    });
  });

  group('test call screen', () {
    String typedLine(WidgetTester tester, String key) {
      final t = tester.widget<Text>(find.descendant(
        of: find.byKey(ValueKey(key)),
        matching: find.byKey(const ValueKey('typed-visible')),
      ));
      return t.textSpan!.toPlainText().replaceAll('\uFFFC', '');
    }

    double entranceOpacity(WidgetTester tester, String key) {
      final o = tester.widget<Opacity>(find
          .descendant(
            of: find.byKey(ValueKey(key)),
            matching: find.byType(Opacity),
          )
          .first);
      return o.opacity;
    }

    Future<void> scrollTo(WidgetTester tester, Finder f) => tester
        .scrollUntilVisible(f, 100, scrollable: find.byType(Scrollable).first);

    const title = "Let's test this out";
    const pick = 'Pick a test conversation:';
    final phoneLine =
        "What's your phone number? ${kAgentVoices[0].name} is going to give you a call!";

    testWidgets('lines type out in order with the agent name, inputs appear',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: TestCallScreen(agent: kAgentVoices[0]),
      ));
      await tester.pump();
      expect(typedLine(tester, 'typed-test-title'), isEmpty);

      // Title partially typed; phone line not started.
      await tester.pump(const Duration(milliseconds: 500));
      final partial = typedLine(tester, 'typed-test-title');
      expect(partial, isNotEmpty);
      expect(partial.length, lessThan(title.length));
      expect(typedLine(tester, 'typed-test-phone'), isEmpty);

      // Title done, phone line typing, phone field not shown yet.
      await tester.pump(const Duration(milliseconds: 1300));
      expect(typedLine(tester, 'typed-test-title'), title);
      final partialPhone = typedLine(tester, 'typed-test-phone');
      expect(partialPhone, isNotEmpty);
      expect(phoneLine.startsWith(partialPhone), isTrue);
      expect(entranceOpacity(tester, 'test-phone-entrance'), 0);

      await tester.pumpAndSettle();
      expect(typedLine(tester, 'typed-test-title'), title);
      expect(typedLine(tester, 'typed-test-phone'), phoneLine);
      expect(phoneLine, contains('Rachel'));
      expect(entranceOpacity(tester, 'test-phone-entrance'), 1);
      await scrollTo(tester, find.byKey(const ValueKey('typed-test-pick')));
      expect(typedLine(tester, 'typed-test-pick'), pick);
      for (var i = 0; i < kTestConversations.length; i++) {
        await scrollTo(tester, find.byKey(ValueKey('test-option-entrance-$i')));
        expect(entranceOpacity(tester, 'test-option-entrance-$i'), 1);
        expect(find.text(kTestConversations[i]), findsOneWidget);
      }
      // Old mission content is gone.
      expect(find.textContaining('Describe a mission'), findsNothing);
      expect(find.textContaining('Agent:'), findsNothing);
      await tester.pumpAndSettle();
      expect(tester.binding.transientCallbackCount, 0);
    });

    testWidgets('phone field accepts phone characters only', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: TestCallScreen(agent: kAgentVoices[0]),
      ));
      await tester.pumpAndSettle();
      final field = find.byKey(const ValueKey('test-phone-field'));
      await tester.enterText(field, '+1 (555) 123-4567abc');
      await tester.pump();
      expect(find.text('+1 (555) 123-4567'), findsOneWidget);
      final widget = tester.widget<TextField>(field);
      expect(widget.keyboardType, TextInputType.phone);
      expect(widget.autofillHints, contains(AutofillHints.telephoneNumber));
    });

    testWidgets('radio options: first preselected, only one selectable',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: TestCallScreen(agent: kAgentVoices[0]),
      ));
      await tester.pumpAndSettle();

      List<Radio<int>> radios() =>
          tester.widgetList<Radio<int>>(find.byType(Radio<int>)).toList();
      await scrollTo(tester, find.byKey(const ValueKey('test-option-2')));
      expect(radios().length, 3);
      // ignore: deprecated_member_use
      expect(radios().map((r) => r.groupValue).toList(), [0, null, null]);
      expect(
        find.text('Play along on the phone call for best results'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('test-option-0')));
      await tester.pump();
      // ignore: deprecated_member_use
      expect(radios().map((r) => r.groupValue).toList(), [0, null, null]);

      // Tapping the radio itself of another option switches the choice.
      await tester.tap(find.byType(Radio<int>).at(2));
      await tester.pump();
      // ignore: deprecated_member_use
      expect(radios().map((r) => r.groupValue).toList(), [null, null, 2]);

      await tester.tap(find.text(kTestConversations[1]));
      await tester.pump();
      // ignore: deprecated_member_use
      expect(radios().map((r) => r.groupValue).toList(), [null, 1, null]);
    });

    testWidgets('reduced motion shows everything immediately', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: TestCallScreen(agent: kAgentVoices[1]),
      ));
      await tester.pump();
      expect(typedLine(tester, 'typed-test-title'), title);
      expect(typedLine(tester, 'typed-test-phone'),
          "What's your phone number? Adam is going to give you a call!");
      expect(entranceOpacity(tester, 'test-phone-entrance'), 1);
      expect(tester.binding.transientCallbackCount, 0);
    });
  });

  group('phone number normalization', () {
    test('10-digit North American numbers get +1', () {
      expect(normalizePhoneNumber('647 459 8398'), '+16474598398');
      expect(normalizePhoneNumber('(647) 459-8398'), '+16474598398');
      expect(normalizePhoneNumber('6474598398'), '+16474598398');
    });
    test('11 digits starting with 1 and +numbers are kept', () {
      expect(normalizePhoneNumber('1 647 459 8398'), '+16474598398');
      expect(normalizePhoneNumber('+1 (647) 459-8398'), '+16474598398');
      expect(normalizePhoneNumber('+44 20 7946 0958'), '+442079460958');
    });
    test('invalid numbers return null', () {
      expect(normalizePhoneNumber(''), isNull);
      expect(normalizePhoneNumber('   '), isNull);
      expect(normalizePhoneNumber('12345'), isNull);
      expect(normalizePhoneNumber('+123'), isNull);
      expect(normalizePhoneNumber('264 745 98398 1'), isNull);
    });
  });

  group('call error messages', () {
    test('are readable', () {
      expect(ApiService.describeCallError(422, '{"detail":[{"msg":"x"}]}'),
          contains('phone number'));
      expect(
          ApiService.describeCallError(
              502, '{"detail":"Twilio error: account suspended"}'),
          "The call couldn't be placed: Twilio error: account suspended");
      expect(ApiService.describeCallError(500, 'oops'),
          'Something went wrong (500). Please try again.');
    });
  });

  group('call me button', () {
    final calls = <Map<String, Object?>>[];
    Completer<void>? pending;
    Object? failWith;

    Future<void> fakePlace({
      required String phoneNumber,
      required String scenario,
      String? voiceId,
      String? agentName,
    }) async {
      calls.add({
        'phone': phoneNumber,
        'scenario': scenario,
        'voice': voiceId,
        'name': agentName,
      });
      if (pending != null) await pending!.future;
      if (failWith != null) throw failWith!;
    }

    setUp(() {
      calls.clear();
      pending = null;
      failWith = null;
    });

    Future<void> open(WidgetTester tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: TestCallScreen(agent: kAgentVoices[0], placeCall: fakePlace),
      ));
      await tester.pumpAndSettle();
    }

    final button = find.byKey(const ValueKey('call-me-button'));

    testWidgets('appears last, full width, labelled Call me', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: TestCallScreen(agent: kAgentVoices[0], placeCall: fakePlace),
      ));
      await tester.pump();
      Opacity entrance() => tester.widget<Opacity>(find
          .descendant(
              of: find.byKey(const ValueKey('call-me-entrance')),
              matching: find.byType(Opacity))
          .first);
      expect(entrance().opacity, 0);
      // Not tappable before it has appeared.
      await tester.tap(button, warnIfMissed: false);
      expect(calls, isEmpty);
      await tester.pumpAndSettle();
      expect(entrance().opacity, 1);
      expect(find.text('Call me'), findsOneWidget);
      expect(tester.getSize(button).width,
          tester.getSize(find.byType(Scaffold)).width.clamp(0, 560) - 48);
    });

    testWidgets('empty or invalid phone shows an error and places no call',
        (tester) async {
      await open(tester);
      await tester.tap(button);
      await tester.pump();
      expect(find.text('Enter your phone number first'), findsOneWidget);
      await tester.enterText(
          find.byKey(const ValueKey('test-phone-field')), '12345');
      await tester.pump();
      expect(find.text('Enter your phone number first'), findsNothing);
      await tester.tap(button);
      await tester.pump();
      expect(find.textContaining('valid phone number'), findsOneWidget);
      expect(calls, isEmpty);
    });

    testWidgets(
        'sends normalized number, scenario and agent; shows loading '
        'then success', (tester) async {
      await open(tester);
      await tester.enterText(
          find.byKey(const ValueKey('test-phone-field')), '(647) 459-8398');
      pending = Completer<void>();
      await tester.tap(button);
      await tester.pump();

      expect(calls, [
        {
          'phone': '+16474598398',
          'scenario': 'restaurant',
          'voice': kAgentVoices[0].id,
          'name': 'Rachel',
        }
      ]);
      expect(find.byKey(const ValueKey('call-me-spinner')), findsOneWidget);
      expect(find.text('Calling…'), findsOneWidget);
      expect(tester.widget<ElevatedButton>(button).onPressed, isNull);
      // Second press while loading does nothing.
      await tester.tap(button, warnIfMissed: false);
      expect(calls.length, 1);

      pending!.complete();
      await tester.pump();
      await tester.pump();
      expect(find.text('Rachel is calling you now'), findsOneWidget);
      expect(find.byKey(const ValueKey('call-me-spinner')), findsNothing);
      expect(find.text('Call me again'), findsOneWidget);
      expect(tester.widget<ElevatedButton>(button).onPressed, isNotNull);
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });

    testWidgets('uses the selected conversation', (tester) async {
      await open(tester);
      await tester.enterText(
          find.byKey(const ValueKey('test-phone-field')), '+1 647 459 8398');
      final opt2 = find.byKey(const ValueKey('test-option-2'));
      await tester.scrollUntilVisible(opt2, 100,
          scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(opt2);
      await tester.pumpAndSettle();
      await tester.tap(opt2);
      await tester.pump();
      await tester.tap(button);
      await tester.pump();
      expect(calls.single['scenario'], 'bank');
      final opt1 = find.byKey(const ValueKey('test-option-1'));
      await tester.scrollUntilVisible(opt1, 100,
          scrollable: find.byType(Scrollable).first);
      await tester.ensureVisible(opt1);
      await tester.pumpAndSettle();
      await tester.tap(opt1);
      await tester.pump();
      await tester.tap(button);
      await tester.pump();
      expect(calls.last['scenario'], 'flight');
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });

    testWidgets('shows readable errors and lets the user retry',
        (tester) async {
      await open(tester);
      await tester.enterText(
          find.byKey(const ValueKey('test-phone-field')), '6474598398');
      failWith =
          const ApiException("The call couldn't be placed: Twilio error");
      await tester.tap(button);
      await tester.pump();
      await tester.pump();
      expect(find.textContaining("The call couldn't be placed: Twilio error"),
          findsOneWidget);
      expect(find.textContaining('is calling you now'), findsNothing);
      expect(tester.widget<ElevatedButton>(button).onPressed, isNotNull);

      failWith = Exception('socket exploded');
      await tester.tap(button);
      await tester.pump();
      await tester.pump();
      expect(find.text("Couldn't place the call. Please try again."),
          findsOneWidget);
      expect(find.textContaining('socket exploded'), findsNothing);
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });

    final dashboard = find.byKey(const ValueKey('continue-dashboard-button'));

    testWidgets('dashboard button fades in with Call me on entrance',
        (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: TestCallScreen(agent: kAgentVoices[0], placeCall: fakePlace),
      ));
      await tester.pump();
      Opacity entrance() => tester.widget<Opacity>(find
          .descendant(
              of: find.byKey(const ValueKey('call-me-entrance')),
              matching: find.byType(Opacity))
          .first);
      expect(entrance().opacity, 0);
      expect(find.text('Skip to Dashboard'), findsOneWidget);
      await tester.tap(dashboard, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(entrance().opacity, 1);
      expect(find.byType(TestCallScreen), findsOneWidget);
      expect(find.text('Call me'), findsOneWidget);
    });

    testWidgets(
        'dashboard reads "Skip to Dashboard" and call label stays "Call me" '
        'until a call succeeds; failure changes nothing', (tester) async {
      await open(tester);
      expect(find.text('Call me'), findsOneWidget);
      expect(dashboard, findsOneWidget);
      expect(find.text('Skip to Dashboard'), findsOneWidget);

      await tester.enterText(
          find.byKey(const ValueKey('test-phone-field')), '6474598398');
      failWith = const ApiException("The call couldn't be placed: oops");
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(calls.length, 1);
      expect(find.text('Call me'), findsOneWidget);
      expect(find.text('Call me again'), findsNothing);
      expect(find.text('Skip to Dashboard'), findsOneWidget);
      expect(find.text('Continue to Dashboard'), findsNothing);
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });

    testWidgets(
        'after success: "Call me again" places another call and dashboard '
        'reads "Continue to Dashboard"', (tester) async {
      await open(tester);
      await tester.enterText(
          find.byKey(const ValueKey('test-phone-field')), '6474598398');
      await tester.tap(button);
      await tester.pumpAndSettle();

      expect(calls.length, 1);
      expect(find.text('Call me'), findsNothing);
      expect(find.text('Call me again'), findsOneWidget);
      expect(find.text('Skip to Dashboard'), findsNothing);
      expect(find.text('Continue to Dashboard'), findsOneWidget);
      expect(tester.getTopLeft(dashboard).dy,
          greaterThan(tester.getBottomLeft(button).dy));
      expect(tester.getSize(dashboard).width, tester.getSize(button).width);

      // Call me again places another call with the same details.
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(calls.length, 2);
      expect(calls.last, calls.first);
      expect(find.text('Continue to Dashboard'), findsOneWidget);

      // A later failure keeps the post-success state.
      failWith = const ApiException('nope');
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.text('Call me again'), findsOneWidget);
      expect(find.text('Continue to Dashboard'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 10));
    });

    testWidgets('Skip to Dashboard opens HomeScreen and clears the stack',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => CallConfig()),
          ChangeNotifierProvider(create: (_) => StorageService()),
          ChangeNotifierProvider(create: (_) => VoiceStorageService()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => TestCallScreen(
                      agent: kAgentVoices[0], placeCall: fakePlace),
                )),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Skip to Dashboard'), findsOneWidget);
      expect(calls, isEmpty);
      await tester.tap(dashboard);
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(TestCallScreen), findsNothing);
      expect(
        Navigator.of(tester.element(find.byType(HomeScreen))).canPop(),
        isFalse,
      );
    });

    testWidgets('Continue to Dashboard opens HomeScreen and clears the stack',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => CallConfig()),
          ChangeNotifierProvider(create: (_) => StorageService()),
          ChangeNotifierProvider(create: (_) => VoiceStorageService()),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => TestCallScreen(
                      agent: kAgentVoices[0], placeCall: fakePlace),
                )),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const ValueKey('test-phone-field')), '6474598398');
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.pumpAndSettle(const Duration(seconds: 10));

      await tester.tap(dashboard);
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(find.byType(TestCallScreen), findsNothing);
      expect(
        Navigator.of(tester.element(find.byType(HomeScreen))).canPop(),
        isFalse,
      );
    });
  });
}
