import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:not_waiting/models/agent_voice.dart';
import 'package:not_waiting/models/call_config.dart';
import 'package:not_waiting/screens/create_voice_screen.dart';
import 'package:not_waiting/screens/home_screen.dart';
import 'package:not_waiting/services/agent_selection_store.dart';
import 'package:not_waiting/services/cloned_voice_store.dart';
import 'package:not_waiting/services/secure_local_store.dart';
import 'package:not_waiting/services/storage_service.dart';
import 'package:not_waiting/services/voice_storage_service.dart';
import 'package:not_waiting/theme/app_theme.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeSecure implements SecureKeyValueBackend {
  @override
  Future<String?> read(String key) async => null;
  @override
  Future<void> write(String key, String value) async {}
  @override
  Future<void> delete(String key) async {}
  @override
  Future<Map<String, String>> readAll() async => {};
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget app() => MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => CallConfig()),
          ChangeNotifierProvider(create: (_) => StorageService()),
          ChangeNotifierProvider(create: (_) => VoiceStorageService()),
        ],
        child: MaterialApp(theme: AppTheme.light(), home: const HomeScreen()),
      );

  final dropdown = find.byWidgetPredicate((w) =>
      w.key is ValueKey<String> &&
      (w.key as ValueKey<String>).value.startsWith('agent-voice-dropdown'));
  final cloneEntry = find.byKey(const ValueKey('agent-voice-personal-clone'));

  Future<void> openDropdown(WidgetTester tester) async {
    await tester.tap(dropdown);
    await tester.pumpAndSettle();
  }

  String? closedLabel(WidgetTester tester) {
    final texts = tester.widgetList<Text>(
        find.descendant(of: dropdown, matching: find.byType(Text)));
    return texts.isEmpty ? null : texts.first.data;
  }

  Finder agentItem(int i) =>
      find.byKey(ValueKey('agent-voice-${kAgentVoices[i].id}'));

  testWidgets('AI Agent Voice sits under Phone number and lists all agents',
      (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(find.text('AI Agent Voice'), findsOneWidget);
    final phoneY = tester.getTopLeft(find.text('Phone number')).dy;
    final voiceY = tester.getTopLeft(find.text('AI Agent Voice')).dy;
    final taskY = tester.getTopLeft(find.text('Task instructions')).dy;
    expect(voiceY, greaterThan(phoneY));
    expect(voiceY, lessThan(taskY));
    expect(closedLabel(tester), kAgentVoices.first.name); // Rachel by default

    await openDropdown(tester);
    expect(cloneEntry, findsOneWidget);
    expect(find.text('Add a personal voice clone!'), findsWidgets);
    final plus = tester.widget<DecoratedBox>(
        find.byKey(const ValueKey('personal-clone-plus')));
    expect((plus.decoration as BoxDecoration).color, Colors.amber);
    expect((plus.decoration as BoxDecoration).shape, BoxShape.circle);
    // "+" is at the right edge of its row.
    final plusRight = tester
        .getTopRight(find.byKey(const ValueKey('personal-clone-plus')))
        .dx;
    final rowRight = tester.getTopRight(cloneEntry).dx;
    expect(plusRight, closeTo(rowRight, 1));
    // Clone entry is first (above Rachel).
    expect(tester.getTopLeft(cloneEntry).dy,
        lessThan(tester.getTopLeft(agentItem(0).last).dy));
    for (var i = 0; i < kAgentVoices.length; i++) {
      expect(agentItem(i), findsWidgets);
      expect(find.text(kAgentVoices[i].description), findsWidgets);
    }
  });

  testWidgets('hides Personal Cloned Voice when has_cloned_voice is true',
      (tester) async {
    SharedPreferences.setMockInitialValues({ClonedVoiceStore.key: true});
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await openDropdown(tester);
    expect(cloneEntry, findsNothing);
    expect(find.text('Add a personal voice clone!'), findsNothing);
    for (var i = 0; i < kAgentVoices.length; i++) {
      expect(agentItem(i), findsWidgets);
    }
  });

  test('ClonedVoiceStore defaults to false and persists', () async {
    const store = ClonedVoiceStore();
    expect(await store.load(), isFalse);
    await store.save(true);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('has_cloned_voice'), isTrue);
    expect(await store.load(), isTrue);
  });

  testWidgets('defaults to the saved agent and persists a new choice',
      (tester) async {
    SharedPreferences.setMockInitialValues(
        {AgentSelectionStore.key: kAgentVoices[3].id});
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(closedLabel(tester), kAgentVoices[3].name); // Charlie

    await openDropdown(tester);
    await tester.tap(find.text(kAgentVoices[5].name).last); // Lily
    await tester.pumpAndSettle();
    expect(closedLabel(tester), kAgentVoices[5].name);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(AgentSelectionStore.key), kAgentVoices[5].id);
  });

  testWidgets(
      'Personal Cloned Voice opens the create-voice screen without '
      'selecting it or setting the flag', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await openDropdown(tester);
    await tester.tap(cloneEntry);
    await tester.pumpAndSettle();
    expect(find.byType(CreateVoiceScreen), findsOneWidget);

    // Leave without cloning.
    Navigator.of(tester.element(find.byType(CreateVoiceScreen))).pop();
    await tester.pumpAndSettle();
    expect(closedLabel(tester), kAgentVoices.first.name);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(ClonedVoiceStore.key) ?? false, isFalse);
    await openDropdown(tester);
    expect(cloneEntry, findsOneWidget);
  });
}
