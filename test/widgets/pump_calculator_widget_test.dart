import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:micudrugtest/data/default_presets.dart';
import 'package:micudrugtest/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('opens directly to calculator with no department selector',
      (tester) async {
    await _openMicu(tester);
    expect(find.text('계산할 부서를 선택해 주세요'), findsNothing);
    expect(find.text('비활성화'), findsNothing);
    expect(find.byKey(const Key('open-settings-button')), findsOneWidget);
    expect(find.byKey(const Key('medication-required-banner')), findsOneWidget);
  });

  for (final key in [selectedDepartmentKey, ...legacySelectedDepartmentKeys]) {
    testWidgets('legacy department selection is ignored ($key)', (tester) async {
      SharedPreferences.setMockInitialValues({key: 'sicu'});
      await _openMicu(tester);
      expect(find.byKey(const Key('medication-required-banner')), findsOneWidget);
      expect(find.text('계산할 부서를 선택해 주세요'), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(selectedDepartmentKey), 'micu');
    });
  }

  testWidgets('calculator requires an explicit medication selection', (
    tester,
  ) async {
    await _openMicu(tester);

    expect(find.byKey(const Key('medication-required-banner')), findsOneWidget);
    expect(find.byKey(const Key('selected-medication-card')), findsNothing);
    expect(
      tester
          .widget<TextFormField>(find.byKey(const Key('weight-field')))
          .enabled,
      isFalse,
    );
    expect(
      tester.widget<TextFormField>(find.byKey(const Key('dose-field'))).enabled,
      isFalse,
    );
    expect(find.text('--'), findsOneWidget);
  });

  testWidgets('changing medication clears dose but keeps patient weight', (
    tester,
  ) async {
    await _openMicu(tester);
    await _selectMedication(tester, 'propofol 400mg');

    final weightInput = _editableTextInside(const Key('weight-field'));
    final doseInput = _editableTextInside(const Key('dose-field'));
    await tester.enterText(weightInput, '70');
    await tester.enterText(doseInput, '10');
    await tester.pump();

    expect(tester.widget<EditableText>(weightInput).controller.text, '70');
    expect(tester.widget<EditableText>(doseInput).controller.text, '10');

    await _selectMedication(tester, 'remifentanil 1mg');

    expect(tester.widget<EditableText>(weightInput).controller.text, '70');
    expect(tester.widget<EditableText>(doseInput).controller.text, isEmpty);
    expect(find.text('--'), findsOneWidget);
    expect(find.textContaining('처방 용량을 다시 입력'), findsOneWidget);
  });

  testWidgets('MICU 1 g/50 mL propofol calculates 2.1 mL/hr at 70 kg', (
    tester,
  ) async {
    await _openMicu(tester);
    await _selectMedication(tester, 'propofol 1g/50mL');

    await tester.enterText(
      _editableTextInside(const Key('weight-field')),
      '70',
    );
    await tester.enterText(
      _editableTextInside(const Key('dose-field')),
      '10',
    );
    await tester.pumpAndSettle();

    expect(find.text('2.1'), findsOneWidget);
    expect(find.textContaining('1 g / 50 mL'), findsWidgets);
    expect(find.textContaining('펌프 단위 0.1 mL/hr'), findsOneWidget);
    expect(find.textContaining('역산한 예상 용량 10 mcg/kg/min'), findsOneWidget);
  });

  testWidgets('a new search clears the previous rate before another drug is selected',
      (tester) async {
    await _openMicu(tester);
    await _selectMedication(tester, 'propofol 1g/50mL');
    final weight = _editableTextInside(const Key('weight-field'));
    final dose = _editableTextInside(const Key('dose-field'));
    await tester.enterText(weight, '70');
    await tester.enterText(dose, '10');
    await tester.pumpAndSettle();
    expect(find.text('2.1'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('preset-search-field')), 'remi');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('selected-medication-card')), findsNothing);
    expect(find.text('2.1'), findsNothing);
    expect(find.text('--'), findsOneWidget);
    expect(tester.widget<TextFormField>(find.byKey(const Key('dose-field'))).enabled,
        isFalse);
    expect(tester.widget<EditableText>(dose).controller.text, isEmpty);
    expect(tester.widget<EditableText>(weight).controller.text, '70');
  });

  testWidgets('invalid and non-positive inputs show immediate reasons', (
    tester,
  ) async {
    await _openMicu(tester);
    await _selectMedication(tester, 'propofol 400mg');

    final weightInput = _editableTextInside(const Key('weight-field'));
    final doseInput = _editableTextInside(const Key('dose-field'));
    await tester.enterText(weightInput, '70');
    await tester.enterText(doseInput, '570abc');
    await tester.pumpAndSettle();

    expect(find.text('숫자만 입력해 주세요.'), findsOneWidget);
    expect(find.text('--'), findsOneWidget);

    await tester.enterText(doseInput, '0');
    await tester.pumpAndSettle();
    expect(find.text('0보다 큰 숫자를 입력해 주세요.'), findsOneWidget);
  });

  testWidgets('dose-range warning is placed directly with the result', (
    tester,
  ) async {
    await _openMicu(tester);
    await _selectMedication(tester, 'propofol 400mg');

    await tester.enterText(
      _editableTextInside(const Key('weight-field')),
      '70',
    );
    await tester.enterText(_editableTextInside(const Key('dose-field')), '5');
    await tester.pumpAndSettle();

    final warning = find.byKey(const Key('result-status-banner'));
    final details = find.byKey(const Key('calculation-details-tile'));
    expect(warning, findsOneWidget);
    expect(find.textContaining('입력한 처방 용량을 확인'), findsOneWidget);
    expect(
        tester.getTopLeft(warning).dy, lessThan(tester.getTopLeft(details).dy));
  });

  testWidgets('new patient clears weight dose result and medication', (
    tester,
  ) async {
    await _openMicu(tester);
    await _selectMedication(tester, 'propofol 400mg');

    final weightInput = _editableTextInside(const Key('weight-field'));
    final doseInput = _editableTextInside(const Key('dose-field'));
    await tester.enterText(weightInput, '70');
    await tester.enterText(doseInput, '10');
    await tester.pumpAndSettle();
    expect(find.text('4.2'), findsOneWidget);

    final newPatientButton = find.byKey(const Key('new-patient-button'));
    await tester.ensureVisible(newPatientButton);
    await tester.tap(newPatientButton);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('medication-required-banner')), findsOneWidget);
    expect(tester.widget<EditableText>(weightInput).controller.text, isEmpty);
    expect(tester.widget<EditableText>(doseInput).controller.text, isEmpty);
    expect(find.text('--'), findsOneWidget);
    expect(find.textContaining('새 환자 입력을 시작'), findsOneWidget);
  });

  testWidgets('settings are separated and explain local-only storage', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await _openMicu(tester);
    await tester.ensureVisible(find.byKey(const Key('open-settings-button')));
    await tester.tap(find.byKey(const Key('open-settings-button')));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('프리셋 목록'), findsOneWidget);
    expect(find.textContaining('현재 기기에만 저장'), findsOneWidget);
    expect(find.text('MICU 프리셋'), findsOneWidget);
    expect(find.byKey(const Key('new-collection-button')), findsOneWidget);
    expect(find.byTooltip('복제하여 저장'), findsNothing);
  });

  testWidgets('previously saved individual presets move into a recoverable personal group',
      (tester) async {
    final original = defaultDepartments.first.presets.first.toJson();
    SharedPreferences.setMockInitialValues({
      storageKey: jsonEncode({
        'micu': [
          {...original, 'id': 'personal_legacy_test', 'name': 'Recovered custom fixture'},
        ],
      }),
    });
    await _openMicu(tester);
    await tester.tap(find.byKey(const Key('open-settings-button')));
    await tester.pumpAndSettle();
    expect(find.text('내 프리셋'), findsOneWidget);
    expect(find.text('Recovered custom fixture'), findsNothing);
    await tester.tap(find.text('내 프리셋'));
    await tester.pumpAndSettle();
    expect(find.text('Recovered custom fixture'), findsOneWidget);
    expect(find.text('약물 1개'), findsOneWidget);
  });

  testWidgets('calculator rows do not overflow at 320 logical pixels', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await _openMicu(tester);
    await _selectMedication(tester, 'propofol 1g/50mL');
    await tester.enterText(
      _editableTextInside(const Key('weight-field')),
      '70',
    );
    await tester.enterText(
      _editableTextInside(const Key('dose-field')),
      '10',
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('2.1'), findsOneWidget);
  });

  testWidgets('preset library can copy a bundled medication without selecting it first',
      (tester) async {
    await _openMicu(tester);
    await tester.tap(find.byKey(const Key('open-settings-button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('preset-library-search')),
      'propofol 1g/50mL',
    );
    await tester.pumpAndSettle();
    final copy = find.byTooltip('복제하여 저장');
    expect(copy, findsOneWidget);
    await tester.ensureVisible(copy);
    await tester.tap(copy);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('collection-name-field')), 'Copy group');
    await tester.tap(find.byKey(const Key('create-collection-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('약물 프리셋 추가'), findsOneWidget);
    expect(tester.widget<EditableText>(
        _editableTextInside(const Key('preset-name-field'))).controller.text,
        contains('propofol'));
    expect(find.byKey(const Key('formula-preview')), findsOneWidget);
  });

  testWidgets('Herben selects diltiazem and displays its Korean brand',
      (tester) async {
    await _openMicu(tester);
    await _selectMedication(tester, 'HERBEN');
    final selected = find.byKey(const Key('selected-medication-card'));
    expect(selected, findsOneWidget);
    expect(find.descendant(of: selected, matching: find.text('diltiazem 50mg')),
        findsOneWidget);
    expect(find.descendant(of: selected, matching: find.textContaining('헤르벤')),
        findsOneWidget);
  });

  testWidgets('ingredient search shows and selects the branded preset',
      (tester) async {
    await _openMicu(tester);
    await _selectMedication(tester, '덱스메데토미딘');
    expect(find.byKey(const Key('selected-medication-card')), findsOneWidget);
    expect(
        find.descendant(
          of: find.byKey(const Key('selected-medication-card')),
          matching: find.textContaining('precedex'),
        ),
        findsOneWidget);
    expect(find.textContaining('프리세덱스'), findsOneWidget);
  });

  testWidgets(
      'Enter never picks an arbitrary concentration from multiple results',
      (tester) async {
    await _openMicu(tester);
    await tester.enterText(
        find.byKey(const Key('preset-search-field')), '디프리반');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('selected-medication-card')), findsNothing);
    expect(find.byKey(const Key('preset-results-list')), findsOneWidget);
  });

  testWidgets(
      'the complete medication list remains scrollable beyond six items',
      (tester) async {
    await _openMicu(tester);
    await tester.tap(find.byKey(const Key('preset-search-field')));
    await tester.pumpAndSettle();
    final lastPreset = defaultDepartments.first.presets.last;
    final lastResult =
        find.byKey(ValueKey('preset-search-result-${lastPreset.id}'));
    final listScrollable = find.descendant(
      of: find.byKey(const Key('preset-results-list')),
      matching: find.byType(Scrollable),
    );
    await tester.ensureVisible(find.byKey(const Key('preset-results-list')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(lastResult, 240,
        scrollable: listScrollable, maxScrolls: 50);
    // Both the nested list and its outer scrolling page must paint after
    // ensureVisible before a result can receive a tap.
    await tester.pumpAndSettle();
    await tester.ensureVisible(lastResult);
    await tester.pumpAndSettle();
    expect(lastResult.hitTestable(), findsOneWidget);
    await tester.tap(lastResult);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('selected-medication-card')), findsOneWidget);
    expect(find.text(lastPreset.name), findsOneWidget);
  });

  testWidgets('custom search names can be saved and found after reloading',
      (tester) async {
    await _openMicu(tester);
    await _selectMedication(tester, 'propofol 1g/50mL');
    final settings = find.byKey(const Key('open-settings-button'));
    await tester.ensureVisible(settings);
    await tester.tap(settings);
    await tester.pumpAndSettle();
    await _createGroup(tester, 'Alias group');
    await _copyFromGroup(tester, 'Alias group');
    final aliases = find.byKey(const Key('search-aliases-field'));
    await tester.ensureVisible(aliases);
    await tester.enterText(aliases, '우리병원상품명, 추가성분명');
    final save = find.byKey(const Key('save-personal-preset-button'));
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('설정 닫기'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(const JjonddeukCalculatorApp());
    await tester.pumpAndSettle();
    await _selectMedication(tester, '우리병원상품명');
    expect(find.textContaining('1 g / 50 mL'), findsWidgets);
    expect(find.textContaining('추가성분명'), findsOneWidget);
  });

  testWidgets('two personal copies persist without overwriting the source preset',
      (tester) async {
    await _openMicu(tester);
    await _selectMedication(tester, 'propofol 1g/50mL');
    final settings = find.byKey(const Key('open-settings-button'));
    await tester.ensureVisible(settings);
    await tester.tap(settings);
    await tester.pumpAndSettle();
    await _createGroup(tester, 'My ICU');
    for (final name in ['Personal A', 'Personal B']) {
      await _copyFromGroup(tester, 'My ICU');
      final nameField = _editableTextInside(const Key('preset-name-field'));
      await tester.ensureVisible(nameField);
      await tester.enterText(nameField, name);
      final save = find.text('내 프리셋 저장');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
    }
    await _createGroup(tester, 'Other ICU');
    await tester.tap(find.byTooltip('설정 닫기'));
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(storageKey)!;
    expect(saved, contains('Personal A'));
    expect(saved, contains('Personal B'));
    expect(saved, contains('personal_'));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(const JjonddeukCalculatorApp());
    await tester.pumpAndSettle();

    final personalList = find.byKey(const Key('open-settings-button'));
    await tester.ensureVisible(personalList);
    await tester.tap(personalList);
    await tester.pumpAndSettle();
    expect(find.text('My ICU'), findsOneWidget);
    expect(find.text('Other ICU'), findsOneWidget);
    expect(find.text('Personal A'), findsNothing);
    expect(find.text('Personal B'), findsNothing);
    await tester.tap(find.text('My ICU'));
    await tester.pumpAndSettle();
    expect(find.text('Personal A'), findsOneWidget);
    expect(find.text('Personal B'), findsOneWidget);
    expect(find.text('약물 2개'), findsOneWidget);
    await tester.tap(find.byTooltip('설정 닫기'));
    await tester.pumpAndSettle();

    // The search list remains usable and the original preset still exists.
    await _selectMedication(tester, 'propofol 1g/50mL');
    expect(find.byKey(const Key('selected-medication-card')), findsOneWidget);
  });

  testWidgets('custom preset preserves mix and non-weight hourly settings after reload',
      (tester) async {
    await _openMicu(tester);
    await tester.tap(find.byKey(const Key('open-settings-button')));
    await tester.pumpAndSettle();
    await _createGroup(tester, 'Custom group');
    final add = find.descendant(
        of: find.ancestor(of: find.text('Custom group'), matching: find.byType(ExpansionTile)),
        matching: find.text('직접 작성'));
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();

    Future<void> enter(Key key, String value) async {
      final field = find.byKey(key);
      await tester.ensureVisible(field);
      await tester.enterText(field, value);
      await tester.pumpAndSettle();
    }

    Future<void> choose(String key, String label) async {
      final field = find.byKey(ValueKey(key));
      await tester.ensureVisible(field);
      await tester.tap(field);
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    await enter(const Key('preset-name-field'), 'Synthetic fixture A');
    await enter(const Key('drug-amount-field'), '10');
    await choose('drug-unit-null', 'mg');
    await enter(const Key('mix-fluid-field'), 'Synthetic mix note');
    await enter(const Key('final-volume-field'), '50');
    await choose('dose-unit-null', 'mg');
    await choose('weight-mode-null', '체중 미사용');
    await choose('time-mode-null', '시간당 (hr)');
    expect(find.textContaining('목표 유지용량 (mg/hr)'), findsOneWidget);
    final save = find.byKey(const Key('save-personal-preset-button'));
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('프리셋 목록'), findsOneWidget);
    await tester.tap(find.byTooltip('설정 닫기'));
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox.shrink());
    await _openMicu(tester);
    await _selectMedication(tester, 'Synthetic fixture A');
    expect(
      tester.widget<TextFormField>(find.byKey(const Key('weight-field'))).enabled,
      isFalse,
    );
    expect(find.text('Synthetic mix note'), findsOneWidget);
    await tester.enterText(_editableTextInside(const Key('dose-field')), '2');
    await tester.pumpAndSettle();
    expect(find.text('10.0'), findsOneWidget);
  });

  testWidgets(
      'large text at 320 pixels keeps search and details readable',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 1100));
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(() {
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      tester.binding.setSurfaceSize(null);
    });
    await _openMicu(tester);
    await _selectMedication(tester, '덱스메데토미딘');
    final details = find.byKey(const Key('calculation-details-tile'));
    await tester.ensureVisible(details);
    await tester.tap(details);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

Future<void> _createGroup(WidgetTester tester, String name) async {
  final create = find.byKey(const Key('new-collection-button'));
  await tester.ensureVisible(create);
  await tester.tap(create);
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('collection-name-field')), name);
  await tester.tap(find.byKey(const Key('create-collection-confirm')));
  await tester.pumpAndSettle();
}

Future<void> _copyFromGroup(WidgetTester tester, String name) async {
  final group = find.ancestor(of: find.text(name), matching: find.byType(ExpansionTile));
  final add = find.descendant(of: group, matching: find.text('기존 약물 추가'));
  await tester.ensureVisible(add);
  await tester.tap(add);
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const Key('source-drug-search')), 'propofol 1g/50mL');
  await tester.pumpAndSettle();
  final source = find.byWidgetPredicate((widget) => widget.key is ValueKey<String> &&
      (widget.key! as ValueKey<String>).value.startsWith('source-preset-'));
  expect(source, findsOneWidget);
  await tester.ensureVisible(source);
  await tester.tap(source);
  await tester.pumpAndSettle();
}

Future<void> _openMicu(WidgetTester tester) async {
  await tester.pumpWidget(const JjonddeukCalculatorApp());
  await tester.pumpAndSettle();
}

Future<void> _selectMedication(WidgetTester tester, String query) async {
  final searchField = find.byKey(const Key('preset-search-field'));
  await tester.enterText(searchField, query);
  await tester.pumpAndSettle();

  final result = find.byWidgetPredicate(
    (widget) =>
        widget.key is ValueKey<String> &&
        (widget.key! as ValueKey<String>).value.startsWith(
              'preset-search-result-',
            ),
  );
  expect(result, findsOneWidget);
  await tester.ensureVisible(result);
  await tester.tap(result);
  await tester.pumpAndSettle();
}

Finder _editableTextInside(Key key) {
  return find.descendant(
    of: find.byKey(key),
    matching: find.byType(EditableText),
  );
}
