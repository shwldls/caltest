import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/default_presets.dart' as preset_data;
import 'models/drug_preset.dart';
import 'services/drug_search.dart';
import 'services/pump_calculator.dart';
import 'services/preset_storage.dart';
import 'services/quest_navigation_stub.dart'
    if (dart.library.js_interop) 'services/quest_navigation_web.dart' as quest;
import 'utils/pump_calculator_text.dart';
import 'widgets/pump_calculator/calculator_section.dart';
import 'widgets/pump_calculator/layout_constants.dart';
import 'widgets/pump_calculator/shared_widgets.dart';

const storageKey = 'icu_infusion_presets_by_department_v3';
const selectedDepartmentKey = 'icu_selected_department_v2';
const presetCollectionsKey = 'icu_preset_collections_v1';
const legacyStorageKeys = [
  'icu_infusion_presets_by_department_v2',
  'icu_infusion_presets_by_department_v1',
];
const legacySelectedDepartmentKeys = ['icu_selected_department_v1'];

void main() {
  runApp(const JjonddeukCalculatorApp());
}

class JjonddeukCalculatorApp extends StatelessWidget {
  const JjonddeukCalculatorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Drug Calculator',
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: snoobiSky,
        colorScheme: ColorScheme.fromSeed(
          seedColor: snoobiBlue,
          primary: snoobiBlue,
          secondary: const Color(0xFFB9DEFF),
          surface: const Color(0xFFFFFFFF),
        ),
      ),
      home: const PumpCalculatorPage(),
    );
  }
}

class PumpCalculatorPage extends StatefulWidget {
  const PumpCalculatorPage({super.key});

  @override
  State<PumpCalculatorPage> createState() => _PumpCalculatorPageState();
}

class _PumpCalculatorPageState extends State<PumpCalculatorPage> {
  final _doseController = TextEditingController();
  final _weightController = TextEditingController();
  final _presetSearchController = TextEditingController();

  final _nameController = TextEditingController();
  final _searchAliasesController = TextEditingController();
  final _minDoseController = TextEditingController();
  final _maxDoseController = TextEditingController();
  final _drugAmountController = TextEditingController();
  final _volumeController = TextEditingController();
  final _rateIncrementController = TextEditingController();
  final _noteController = TextEditingController();
  final _mixFluidController = TextEditingController();

  final _calculatorFormKey = GlobalKey<FormState>();
  final _editorFormKey = GlobalKey<FormState>();

  late Map<String, List<DrugPreset>> _presetsByDepartment;
  static const _departmentId = 'micu';
  String? _selectedPresetId;
  String _resultValue = '--';
  String _resultDetail = '';
  bool _resultError = false;
  bool _resultDoseWarning = false;
  bool? _editorUseWeight;
  DoseAmountUnit? _editorDoseAmountUnit;
  DoseAmountUnit? _editorDrugAmountUnit;
  String? _editingPresetId;
  String? _editingCollectionId;
  final Map<String, String> _collectionNames = {};
  final Map<String, String> _collectionByPresetId = {};
  static const _micuCollectionId = 'bundled_micu';
  static const _legacyCollectionId = 'legacy_personal';
  bool _isLoading = true;
  String? _selectedTimeUnit;
  String _presetSearchQuery = '';
  bool _isPresetSearchOpen = false;
  bool get _isCreatingPreset => _editingPresetId == null;

  @override
  void initState() {
    super.initState();
    _presetsByDepartment = preset_data.defaultPresetMap();
    _loadState();
  }

  @override
  void dispose() {
    _doseController.dispose();
    _weightController.dispose();
    _presetSearchController.dispose();
    _nameController.dispose();
    _searchAliasesController.dispose();
    _minDoseController.dispose();
    _maxDoseController.dispose();
    _drugAmountController.dispose();
    _volumeController.dispose();
    _rateIncrementController.dispose();
    _noteController.dispose();
    _mixFluidController.dispose();
    super.dispose();
  }

  Future<void> _loadState() async {
    final prefs = await SharedPreferences.getInstance();
    final currentRaw = prefs.getString(storageKey);
    final legacyRaw = readFirstLegacyString(prefs, legacyStorageKeys);
    final mergedMap = migratePresetMap(
      currentRaw: currentRaw,
      legacyRaw: legacyRaw,
      addMissingMicuPropofol1g50Ml:
          currentRaw == null || currentRaw.trim().isEmpty,
    );

    if (!mounted) return;

    setState(() {
      _presetsByDepartment = mergedMap;
      _presetsByDepartment[_departmentId] = _mergeMicuPresets(
        mergedMap[_departmentId] ?? const [],
      );
      _restoreCollections(prefs.getString(presetCollectionsKey));
      _selectedPresetId = null;
      _isLoading = false;
    });

    await _saveState();
  }

  Future<void> _saveState() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(selectedDepartmentKey, _departmentId);
    await prefs.setString(
      storageKey,
      jsonEncode(
        _presetsByDepartment.map(
          (key, value) =>
              MapEntry(key, value.map((preset) => preset.toJson()).toList()),
        ),
      ),
    );
    await prefs.setString(presetCollectionsKey, jsonEncode({
      'names': _collectionNames,
      'membership': _collectionByPresetId,
    }));
    await removeLegacyKeys(prefs, legacySelectedDepartmentKeys);
    await removeLegacyKeys(prefs, legacyStorageKeys);
  }

  List<DrugPreset> get _currentPresets =>
      _presetsByDepartment[_departmentId] ?? const [];

  List<DrugPreset> get _bundledPresets => preset_data.defaultDepartments
      .firstWhere((department) => department.id == _departmentId)
      .presets;

  String _presetFingerprint(DrugPreset preset) =>
      jsonEncode(preset.toJson()..remove('id'));

  // Keep the bundled MICU list immutable and preserve any legacy custom
  // variants as personal copies, including an old edited bundled entry.
  List<DrugPreset> _mergeMicuPresets(List<DrugPreset> saved) {
    final remaining = <String, int>{};
    for (final preset in _bundledPresets) {
      final key = _presetFingerprint(preset);
      remaining[key] = (remaining[key] ?? 0) + 1;
    }
    final personal = <DrugPreset>[];
    for (final preset in saved) {
      final key = _presetFingerprint(preset);
      if (!preset.id.startsWith('personal_') && (remaining[key] ?? 0) > 0) {
        remaining[key] = remaining[key]! - 1;
        continue;
      }
      personal.add(preset.id.startsWith('personal_')
          ? preset
          : DrugPreset.fromJson({
              ...preset.toJson(),
              'id': 'personal_${uniqueId()}',
            }));
    }
    return preset_data.ensureUniquePresetIds([
      ..._bundledPresets.map((preset) => preset.copy()),
      ...personal,
    ]);
  }

  List<DrugPreset> get _personalPresets =>
      _currentPresets.where((preset) => preset.id.startsWith('personal_')).toList();

  List<DrugPreset> get _micuPresets =>
      _currentPresets.where((preset) => !preset.id.startsWith('personal_')).toList();

  void _restoreCollections(String? raw) {
    _collectionNames.clear();
    _collectionByPresetId.clear();
    try {
      final decoded = raw == null ? null : jsonDecode(raw);
      if (decoded is Map) {
        final names = decoded['names'];
        if (names is Map) {
          for (final entry in names.entries) {
            if (entry.key is String && entry.value is String &&
                entry.key != _micuCollectionId &&
                (entry.value as String).trim().isNotEmpty) {
              _collectionNames[entry.key as String] = (entry.value as String).trim();
            }
          }
        }
        final membership = decoded['membership'];
        if (membership is Map) {
          for (final preset in _personalPresets) {
            final id = membership[preset.id];
            if (id is String && _collectionNames.containsKey(id)) {
              _collectionByPresetId[preset.id] = id;
            }
          }
        }
      }
    } catch (_) {
      // Recover the medications even if old collection metadata is malformed.
    }
    for (final preset in _personalPresets) {
      if (!_collectionByPresetId.containsKey(preset.id)) {
        final defaultGroup = _collectionNames.entries
            .where((entry) => entry.value == '내 프리셋')
            .firstOrNull?.key ?? _legacyCollectionId;
        _collectionNames.putIfAbsent(defaultGroup, () => '내 프리셋');
        _collectionByPresetId[preset.id] = defaultGroup;
      }
    }
  }

  List<DrugPreset> _presetsInCollection(String id) => id == _micuCollectionId
      ? _micuPresets
      : _personalPresets.where((preset) => _collectionByPresetId[preset.id] == id).toList();

  String _collectionName(String id) => id == _micuCollectionId
      ? 'MICU 프리셋'
      : _collectionNames[id] ?? '내 프리셋';

  String _presetCollectionName(DrugPreset preset) =>
      _collectionName(_collectionByPresetId[preset.id] ?? _micuCollectionId);

  Future<String?> _createCollection(BuildContext sheetContext) async {
    final formKey = GlobalKey<FormState>();
    String name = '';
    final result = await showDialog<String>(
      context: sheetContext,
      builder: (dialogContext) => AlertDialog(
        title: const Text('새 프리셋 묶음'),
        content: Form(
          key: formKey,
          child: TextFormField(
            key: const Key('collection-name-field'),
            autofocus: true,
            decoration: editorDecoration('프리셋 이름'),
            onChanged: (value) => name = value.trim(),
            validator: (value) {
              final label = value?.trim() ?? '';
              if (label.isEmpty) return '프리셋 이름을 입력해 주세요.';
              if (label.toLowerCase() == 'micu 프리셋' ||
                  _collectionNames.values.any((item) => item.toLowerCase() == label.toLowerCase())) {
                return '이미 사용 중인 이름입니다.';
              }
              return null;
            },
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('취소')),
          FilledButton(
            key: const Key('create-collection-confirm'),
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(dialogContext, name);
              }
            },
            child: const Text('만들기'),
          ),
        ],
      ),
    );
    if (result == null || !mounted) return null;
    final id = 'collection_${uniqueId()}';
    setState(() => _collectionNames[id] = result);
    await _saveState();
    return id;
  }

  Future<String?> _selectCopyCollection(BuildContext sheetContext) async {
    if (_collectionNames.isEmpty) return _createCollection(sheetContext);
    final selected = await showDialog<String>(
      context: sheetContext,
      builder: (context) => AlertDialog(
        title: const Text('추가할 프리셋 묶음 선택'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final entry in _collectionNames.entries)
                  ListTile(
                    title: Text(entry.value),
                    onTap: () => Navigator.pop(context, entry.key),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.pop(context, '__new__'), child: const Text('새 묶음')),
        ],
      ),
    );
    if (selected == '__new__' && sheetContext.mounted) {
      return _createCollection(sheetContext);
    }
    return selected;
  }

  DrugPreset? get _selectedPreset {
    for (final preset in _currentPresets) {
      if (preset.id == _selectedPresetId) return preset;
    }
    return null;
  }

  List<DrugPreset> get _presetSearchResults =>
      searchDrugPresets(_currentPresets, _presetSearchQuery);

  void _applyDefaultResult([String? detail]) {
    _resultValue = '--';
    _resultDetail = detail ?? '';
    _resultError = false;
    _resultDoseWarning = false;
  }

  void _resetResult([String? detail]) {
    setState(() {
      _applyDefaultResult(detail);
    });
  }

  void _clearPresetSearchState() {
    _presetSearchQuery = '';
    _isPresetSearchOpen = false;
  }

  void _clearPresetSearchField() {
    if (_presetSearchController.text.isNotEmpty) {
      _presetSearchController.clear();
    }
  }

  void _changeSelectedPreset(String? presetId) {
    setState(() {
      _selectedPresetId = presetId;
      _clearPresetSearchState();
      _doseController.clear();
      _applyDefaultResult('약물이 변경되어 처방 용량을 다시 입력해 주세요.');
    });
    _clearPresetSearchField();
    FocusManager.instance.primaryFocus?.unfocus();
  }

  void _startNewPatient() {
    setState(() {
      _selectedPresetId = null;
      _doseController.clear();
      _weightController.clear();
      _clearPresetSearchState();
      _applyDefaultResult('새 환자 입력을 시작합니다. 약물을 선택해 주세요.');
    });
    _clearPresetSearchField();
    FocusManager.instance.primaryFocus?.unfocus();
  }

  void _populateEditor(DrugPreset? preset, {required String collectionId, bool copy = false}) {
    _editingCollectionId = collectionId;
    _editingPresetId = copy ? null : preset?.id;
    _nameController.text = preset?.name ?? '';
    if (copy && preset != null && _presetsInCollection(collectionId).any(
      (item) => item.name.trim().toLowerCase() == preset.name.trim().toLowerCase(),
    )) {
      _nameController.text = '${preset.name} (복제)';
    }
    _searchAliasesController.text = preset?.searchAliases.join(', ') ?? '';
    _minDoseController.text = preset?.minDose?.toString() ?? '';
    _maxDoseController.text = preset?.maxDose?.toString() ?? '';
    _drugAmountController.text = preset?.drugAmount.toString() ?? '';
    _volumeController.text = preset?.volumeMl.toString() ?? '';
    _rateIncrementController.text = preset?.rateIncrementMlPerHr.toString() ?? '0.1';
    _noteController.text = preset?.note ?? '';
    _mixFluidController.text = preset?.mixFluid ?? '';
    if (copy && preset != null && _mixFluidController.text.trim().isEmpty) {
      final noteHasMix = preset.note.split('\n').any(
        (line) => line.trimLeft().toLowerCase().startsWith('mix'),
      );
      if (noteHasMix) {
        _mixFluidController.text = extractMixLine(preset.note, preset.name);
      }
    }
    _editorDoseAmountUnit =
        preset == null ? null : parseDoseAmountUnit(preset.doseUnit);
    _editorDrugAmountUnit =
        preset == null ? null : parseDrugAmountUnit(preset.drugUnit);
    _selectedTimeUnit = preset?.timeUnit;
    _editorUseWeight = preset?.useWeight;
  }

  String? get _editorDoseUnit {
    if (_editorDoseAmountUnit == null ||
        _selectedTimeUnit == null ||
        _editorUseWeight == null) {
      return null;
    }
    final amount = doseAmountUnitLabel(_editorDoseAmountUnit!);
    return '$amount${_editorUseWeight! ? '/kg' : ''}/$_selectedTimeUnit';
  }

  void _autoCalculate() {
    final preset = _selectedPreset;
    if (preset == null) {
      _resetResult();
      return;
    }

    final dose = double.tryParse(_doseController.text.trim());
    final weight = double.tryParse(_weightController.text.trim());

    if (!isFinitePositive(dose) ||
        (preset.useWeight && !isFinitePositive(weight))) {
      _resetResult();
      return;
    }
    final validDose = dose!;

    try {
      final presetError = validatePreset(preset);
      if (presetError != null) {
        throw CalculationInputException(presetError);
      }
      final targetRangeWarning = validateDoseRange(validDose, preset);
      final rate = calculateRate(
        dose: validDose,
        weight: weight ?? 0,
        preset: preset,
      );
      final roundedRate = roundCalculatedRate(rate, preset);
      if (roundedRate <= 0 && rate > 0) {
        setState(() {
          _resultValue = '설정 확인';
          _resultDetail =
              '원계산 ${formatCalculatedValue(rate)} mL/hr가 펌프 단위로 반올림하면 0 mL/hr가 됩니다. 농도와 펌프 단위를 확인해 주세요.';
          _resultError = true;
          _resultDoseWarning = true;
        });
        return;
      }
      final deliveredDose = calculateDoseFromRate(
        rateMlPerHr: roundedRate,
        weight: weight ?? 0,
        preset: preset,
      );
      final deliveredRangeWarning = validateDoseRange(deliveredDose, preset);
      final rangeWarning = targetRangeWarning != null
          ? '입력한 처방 용량을 확인해 주세요. $targetRangeWarning'
          : deliveredRangeWarning == null
              ? null
              : '반올림 후 예상 용량을 확인해 주세요. $deliveredRangeWarning';
      final calculationSummary =
          '원계산 ${formatCalculatedValue(rate)} mL/hr · 펌프 단위 '
          '${formatNumber(preset.rateIncrementMlPerHr)} mL/hr\n'
          '표시 속도로 역산한 예상 용량 ${formatCalculatedValue(deliveredDose)} ${preset.doseUnit}';

      setState(() {
        _resultValue = formatCalculatedRate(roundedRate, preset);
        _resultDetail = rangeWarning == null
            ? calculationSummary
            : '$rangeWarning\n$calculationSummary';
        _resultError = rangeWarning != null;
        _resultDoseWarning = rangeWarning != null;
      });
    } on CalculationInputException catch (error) {
      setState(() {
        _resultValue = '설정 확인';
        _resultDetail = error.message;
        _resultError = true;
        _resultDoseWarning = false;
      });
    }
  }

  Future<bool> _savePreset(BuildContext sheetContext) async {
    if (!(_editorFormKey.currentState?.validate() ?? false)) return false;
    final doseUnit = _editorDoseUnit;
    final drugUnit = _editorDrugAmountUnit;
    final drugAmount = double.tryParse(_drugAmountController.text.trim());
    final volumeMl = double.tryParse(_volumeController.text.trim());
    final rateIncrement = double.tryParse(_rateIncrementController.text.trim());
    final minDose = double.tryParse(_minDoseController.text.trim());
    final maxDose = double.tryParse(_maxDoseController.text.trim());
    final presetName = _nameController.text.trim();

    if (doseUnit == null || drugUnit == null || drugAmount == null ||
        volumeMl == null || rateIncrement == null) {
      _showSnackBar('필수 단위와 수치를 모두 확인해 주세요.');
      return false;
    }
    final collectionId = _editingCollectionId;
    if (collectionId == null || !_collectionNames.containsKey(collectionId)) {
      _showSnackBar('저장할 프리셋 묶음을 먼저 선택해 주세요.');
      return false;
    }
    if (_presetsInCollection(collectionId).any((item) =>
        item.id != _editingPresetId &&
        item.name.trim().toLowerCase() == presetName.toLowerCase())) {
      _showSnackBar('이 묶음 안에서 구별되는 약물 이름을 입력해 주세요.');
      return false;
    }
    if (_editingPresetId != null &&
        !_personalPresets.any((item) => item.id == _editingPresetId)) {
      _showSnackBar('기본 MICU 프리셋은 복제한 뒤 수정할 수 있습니다.');
      return false;
    }
    final preset = DrugPreset(
      id: _editingPresetId ?? 'personal_${uniqueId()}',
      name: presetName,
      searchAliases: parseSearchAliases(_searchAliasesController.text),
      doseUnit: normalizeDoseUnitLabel(doseUnit),
      minDose: minDose,
      maxDose: maxDose,
      drugAmount: drugAmount,
      drugUnit: normalizeAmountUnitLabel(doseAmountUnitLabel(drugUnit)),
      volumeMl: volumeMl,
      timeUnit: _selectedTimeUnit!,
      useWeight: _editorUseWeight!,
      mixFluid: _mixFluidController.text.trim(),
      note: _noteController.text.trim(),
      rateIncrementMlPerHr: rateIncrement,
    );

    final presetError = validatePreset(preset);
    if (presetError != null) {
      if (!sheetContext.mounted) return false;
      await showDialog<void>(
        context: sheetContext,
        builder: (context) => AlertDialog(
          title: const Text('프리셋 설정 확인'),
          content: Text(presetError),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context),
                child: const Text('확인')),
          ],
        ),
      );
      return false;
    }

    final updated = upsertPreset(_currentPresets, preset);
    setState(() {
      _presetsByDepartment[_departmentId] = updated;
      _collectionByPresetId[preset.id] = collectionId;
      _selectedPresetId = preset.id;
      _clearPresetSearchState();
      _doseController.clear();
      _applyDefaultResult(
        '${preset.name} 프리셋을 저장했습니다. 목표 유지용량을 다시 입력해 주세요.',
      );
    });
    _clearPresetSearchField();
    await _saveState();
    return true;
  }

  Future<void> _deletePersonalPreset(DrugPreset preset) async {
    if (!preset.id.startsWith('personal_')) return;
    final confirmed = await _confirm(
      title: '내 프리셋 삭제',
      message: '${preset.name} 프리셋을 삭제할까요?',
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _presetsByDepartment[_departmentId] = _currentPresets
          .where((item) => item.id != preset.id).toList();
      _collectionByPresetId.remove(preset.id);
      if (_selectedPresetId == preset.id) {
        _selectedPresetId = null;
        _doseController.clear();
        _applyDefaultResult('프리셋이 삭제되었습니다. 약물을 다시 선택해 주세요.');
      }
    });
    await _saveState();
  }

  Future<void> _resetPersonalPresets() async {
    final confirmed = await _confirm(
      title: '내 프리셋 초기화',
      message: '개인 프리셋 묶음과 그 안에 저장한 약물을 모두 삭제할까요? 기존 MICU 약물은 유지됩니다.',
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _presetsByDepartment[_departmentId] =
          _bundledPresets.map((preset) => preset.copy()).toList();
      _collectionNames.clear();
      _collectionByPresetId.clear();
      _selectedPresetId = null;
      _doseController.clear();
      _weightController.clear();
      _clearPresetSearchState();
      _applyDefaultResult('내 프리셋을 초기화했습니다.');
    });
    _clearPresetSearchField();
    await _saveState();
  }

  Future<bool> _confirm({
    required String title,
    required String message,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('취소'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('확인'),
          ),
        ],
      ),
    );

    return result ?? false;
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      backgroundColor: snoobiSky,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(10, 12, 10, 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: calculatorMaxWidth),
              child: CalculatorSection(
                selectedPresetId: _selectedPresetId,
                selectedPreset: _selectedPreset,
                personalPresets: _personalPresets,
                presetGroupLabels: {
                  for (final preset in _currentPresets) preset.id: _presetCollectionName(preset),
                },
                doseController: _doseController,
                weightController: _weightController,
                resultValue: _resultValue,
                resultDetail: _resultDetail,
                resultError: _resultError,
                resultDoseWarning: _resultDoseWarning,
                calculatorFormKey: _calculatorFormKey,
                presetSearchController: _presetSearchController,
                presetSearchQuery: _presetSearchQuery,
                presetSearchResults: _presetSearchResults,
                showPresetSearchResults: _isPresetSearchOpen,
                onPresetSearchTap: () {
                  setState(() => _isPresetSearchOpen = true);
                },
                onPresetSearchChanged: (value) {
                  setState(() {
                    if (value.trim().isNotEmpty && _selectedPresetId != null) {
                      _selectedPresetId = null;
                      _doseController.clear();
                      _applyDefaultResult();
                    }
                    _presetSearchQuery = value;
                    _isPresetSearchOpen = true;
                  });
                },
                onPresetSearchSelected: _changeSelectedPreset,
                onClearPresetSearch: () {
                  setState(() => _clearPresetSearchState());
                  _clearPresetSearchField();
                  FocusManager.instance.primaryFocus?.unfocus();
                },
                onStartNewPatient: _startNewPatient,
                onOpenSettings: _showPresetManager,
                onOpenQuest: quest.openQuest,
                onDoseChanged: _autoCalculate,
                onWeightChanged: _autoCalculate,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showPresetManager() async {
    FocusManager.instance.primaryFocus?.unfocus();
    var mode = 'list';
    var query = '';
    var sourceQuery = '';
    String? sourceCollectionId;
    final expanded = <String>{};
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: snoobiPaper,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, refreshSheet) {
          void openEditor(DrugPreset? preset, String groupId, {bool copy = false}) {
            _populateEditor(preset, collectionId: groupId, copy: copy);
            expanded.add(groupId);
            refreshSheet(() => mode = 'editor');
          }

          void showList() {
            refreshSheet(() {
              mode = 'list';
              query = '';
            });
          }

          void openSource(String groupId) {
            sourceCollectionId = groupId;
            refreshSheet(() {
              mode = 'source';
              sourceQuery = '';
            });
          }

          Future<void> copyToCollection(DrugPreset preset) async {
            final groupId = await _selectCopyCollection(sheetContext);
            if (groupId != null && sheetContext.mounted) {
              openEditor(preset, groupId, copy: true);
            }
          }

          Widget collectionCard(String groupId) {
            final name = _collectionName(groupId);
            final all = _presetsInCollection(groupId);
            final matches = query.trim().isEmpty ||
                    name.toLowerCase().contains(query.trim().toLowerCase())
                ? all
                : searchDrugPresets(all, query);
            if (query.trim().isNotEmpty && matches.isEmpty &&
                !name.toLowerCase().contains(query.trim().toLowerCase())) {
              return const SizedBox.shrink();
            }
            final isMicu = groupId == _micuCollectionId;
            return Card(
              elevation: 0,
              color: snoobiSky,
              margin: const EdgeInsets.only(bottom: 10),
              child: ExpansionTile(
                key: ValueKey('collection-$groupId-${query.trim().isNotEmpty}'),
                initiallyExpanded: expanded.contains(groupId) || query.trim().isNotEmpty,
                onExpansionChanged: (open) {
                  if (open) {
                    expanded.add(groupId);
                  } else {
                    expanded.remove(groupId);
                  }
                },
                leading: Icon(isMicu ? Icons.local_hospital_outlined : Icons.folder_outlined,
                    color: snoobiBlue),
                title: Text(name, style: const TextStyle(fontWeight: FontWeight.w800, color: snoobiInk)),
                subtitle: Text('약물 ${all.length}개${isMicu ? ' · 기본 제공' : ''}'),
                tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                children: [
                  if (!isMicu) ...[
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        FilledButton.icon(
                          key: ValueKey('add-existing-$groupId'),
                          onPressed: () => openSource(groupId),
                          icon: const Icon(Icons.playlist_add_rounded, size: 17),
                          label: const Text('기존 약물 추가'),
                        ),
                        OutlinedButton.icon(
                          key: ValueKey('add-custom-$groupId'),
                          onPressed: () => openEditor(null, groupId),
                          icon: const Icon(Icons.edit_outlined, size: 17),
                          label: const Text('직접 작성'),
                        ),
                      ],
                    ),
                    if (all.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child: Text('아직 약물이 없습니다. 원하는 약물을 하나씩 추가하세요.'),
                      ),
                  ],
                  for (final preset in matches)
                    _presetLibraryTile(
                      preset,
                      onSelect: () {
                        _changeSelectedPreset(preset.id);
                        Navigator.pop(sheetContext);
                      },
                      onCopy: () => copyToCollection(preset),
                      onEdit: isMicu ? null : () => openEditor(preset, groupId),
                      onDelete: isMicu ? null : () async {
                        await _deletePersonalPreset(preset);
                        if (sheetContext.mounted) refreshSheet(() {});
                      },
                    ),
                ],
              ),
            );
          }

          return FractionallySizedBox(
            heightFactor: 0.94,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
                  child: Row(
                    children: [
                      if (mode != 'list')
                        IconButton(
                          tooltip: '프리셋 목록으로',
                          onPressed: showList,
                          icon: const Icon(Icons.arrow_back_rounded),
                        ),
                      Expanded(
                        child: Text(
                          mode == 'editor'
                              ? (_isCreatingPreset ? '약물 프리셋 추가' : '약물 프리셋 수정')
                              : mode == 'source' ? '추가할 약물 선택' : '프리셋 목록',
                          style: const TextStyle(
                              fontSize: 20, fontWeight: FontWeight.w800, color: snoobiInk),
                        ),
                      ),
                      IconButton(
                        tooltip: '설정 닫기',
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: SingleChildScrollView(
                    key: ValueKey(mode),
                    padding: EdgeInsets.fromLTRB(
                        16, 16, 16, 24 + MediaQuery.viewInsetsOf(context).bottom),
                    child: mode == 'editor'
                        ? _buildPresetEditor(
                            sheetContext: sheetContext,
                            refreshSheet: refreshSheet,
                            onSaved: showList,
                          )
                        : mode == 'source'
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text('저장할 묶음: ${_collectionName(sourceCollectionId!)}',
                                      style: const TextStyle(color: snoobiInk, fontWeight: FontWeight.w700)),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    key: const Key('source-drug-search'),
                                    initialValue: sourceQuery,
                                    decoration: rowDecoration(hint: '상품명 또는 성분명 검색')
                                        .copyWith(prefixIcon: const Icon(Icons.search_rounded)),
                                    onChanged: (value) => refreshSheet(() => sourceQuery = value),
                                  ),
                                  const SizedBox(height: 10),
                                  for (final preset in searchDrugPresets(_currentPresets, sourceQuery))
                                    Card(
                                      key: ValueKey('source-preset-${preset.id}'),
                                      elevation: 0,
                                      color: snoobiSky,
                                      child: ListTile(
                                        title: Text(preset.name),
                                        subtitle: Text('${_presetCollectionName(preset)} · ${reservoirSummary(
                                          drugAmount: preset.drugAmount,
                                          drugUnit: preset.drugUnit,
                                          volumeMl: preset.volumeMl,
                                          doseUnit: preset.doseUnit,
                                        )}'),
                                        trailing: const Icon(Icons.add_circle_outline),
                                        onTap: () => openEditor(preset, sourceCollectionId!, copy: true),
                                      ),
                                    ),
                                ],
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const Text(
                                    '프리셋 묶음을 펼쳐 약물을 선택하거나, 나만의 묶음을 만들어 약물을 추가하세요.',
                                    style: TextStyle(color: snoobiMuted, height: 1.5),
                                  ),
                                  const SizedBox(height: 12),
                                  FilledButton.icon(
                                    key: const Key('new-collection-button'),
                                    onPressed: () async {
                                      final id = await _createCollection(sheetContext);
                                      if (id != null && sheetContext.mounted) {
                                        expanded.add(id);
                                        refreshSheet(() => query = '');
                                      }
                                    },
                                    icon: const Icon(Icons.create_new_folder_outlined),
                                    label: const Text('새 프리셋 묶음 만들기'),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    initialValue: query,
                                    key: const Key('preset-library-search'),
                                    decoration: rowDecoration(hint: '묶음 이름 또는 약물 검색')
                                        .copyWith(prefixIcon: const Icon(Icons.search_rounded)),
                                    onChanged: (value) => refreshSheet(() => query = value),
                                  ),
                                  const SizedBox(height: 18),
                                  collectionCard(_micuCollectionId),
                                  for (final id in _collectionNames.keys)
                                    collectionCard(id),
                                  const SizedBox(height: 8),
                                  const Text(
                                    '개인 묶음과 약물은 이 브라우저의 현재 기기에만 저장됩니다. 환자 체중과 용량은 저장하지 않습니다.',
                                    style: TextStyle(color: snoobiMuted, fontSize: 12, height: 1.5),
                                  ),
                                  if (_collectionNames.isNotEmpty) ...[
                                    const SizedBox(height: 12),
                                    OutlinedButton.icon(
                                      key: const Key('reset-presets-button'),
                                      onPressed: () async {
                                        await _resetPersonalPresets();
                                        if (sheetContext.mounted) refreshSheet(() {});
                                      },
                                      icon: const Icon(Icons.restore_rounded),
                                      label: const Text('개인 프리셋 묶음 초기화'),
                                    ),
                                  ],
                                ],
                              ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _presetLibraryTile(
    DrugPreset preset, {
    required VoidCallback onSelect,
    required VoidCallback onCopy,
    VoidCallback? onEdit,
    VoidCallback? onDelete,
  }) {
    return Card(
      key: ValueKey('library-preset-${preset.id}'),
      elevation: 0,
      margin: const EdgeInsets.only(top: 8),
      color: snoobiSky,
      child: ListTile(
        title: Text(preset.name, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(reservoirSummary(
          drugAmount: preset.drugAmount,
          drugUnit: preset.drugUnit,
          volumeMl: preset.volumeMl,
          doseUnit: preset.doseUnit,
        )),
        onTap: onSelect,
        trailing: onEdit == null
            ? Tooltip(
                message: '복제하여 저장',
                child: TextButton.icon(
                  key: ValueKey('copy-library-preset-${preset.id}'),
                  onPressed: onCopy,
                  icon: const Icon(Icons.content_copy_rounded, size: 16),
                  label: const Text('복제'),
                ),
              )
            : PopupMenuButton<String>(
                tooltip: '내 프리셋 관리',
                onSelected: (action) {
                  if (action == 'edit') onEdit();
                  if (action == 'copy') onCopy();
                  if (action == 'delete') onDelete?.call();
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 'edit', child: Text('수정')),
                  PopupMenuItem(value: 'copy', child: Text('복제')),
                  PopupMenuItem(value: 'delete', child: Text('삭제')),
                ],
              ),
      ),
    );
  }

  Widget _buildPresetEditor({
    required BuildContext sheetContext,
    required StateSetter refreshSheet,
    required VoidCallback onSaved,
  }) {
    final doseUnit = _editorDoseUnit;
    final timeUnit = _selectedTimeUnit;
    final weight = _editorUseWeight;
    String formula = '용량 단위, 시간 기준, 체중 사용 여부를 선택하면 계산식이 표시됩니다.';
    if (doseUnit != null && timeUnit != null && weight != null) {
      formula = '목표 유지용량 ($doseUnit) × '
          '${weight ? '체중 (kg) × ' : ''}'
          '${timeUnitFactorLabel(timeUnit)} × 최종 혼합 부피 (mL) '
          '÷ 단위 환산된 총 약물량';
    }
    return Form(
      key: _editorFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('저장할 묶음: ${_collectionName(_editingCollectionId!)}',
              style: const TextStyle(fontWeight: FontWeight.w800, color: snoobiBlue)),
          const SizedBox(height: 12),
          const Text('약물과 희석액', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: snoobiInk)),
          const SizedBox(height: 6),
          const Text('복제한 경우 기존 설정과 메모가 유지됩니다. 변경한 농도·단위 및 등록 범위를 확인하세요.',
              style: TextStyle(fontSize: 12, height: 1.5, color: snoobiMuted)),
          const SizedBox(height: 10),
          EditorField(
            key: const Key('preset-name-field'),
            controller: _nameController,
            label: '약물명 / 구분 이름',
            width: double.infinity,
          ),
          const SizedBox(height: 12),
          EditorField(
            key: const Key('drug-amount-field'),
            controller: _drugAmountController,
            label: '총 약물량',
            width: double.infinity,
            isNumeric: true,
            mustBePositive: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<DoseAmountUnit>(
            key: ValueKey('drug-unit-${_editorDrugAmountUnit?.name}'),
            initialValue: _editorDrugAmountUnit,
            decoration: editorDecoration('총 약물량 단위'),
            items: DoseAmountUnit.values.map((unit) => DropdownMenuItem(
              value: unit, child: Text(doseAmountUnitLabel(unit)),
            )).toList(),
            validator: (value) => value == null ? '총 약물량 단위를 선택해 주세요.' : null,
            onChanged: (value) => refreshSheet(() => _editorDrugAmountUnit = value),
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('mix-fluid-field'),
            controller: _mixFluidController,
            decoration: editorDecoration('Mix fluid / 희석액 정보 (선택)').copyWith(
              helperText: '희석액 종류와 양을 메모합니다. 계산에는 아래 최종 혼합 부피를 사용합니다.',
              helperMaxLines: 3,
            ),
            maxLines: 2,
          ),
          const SizedBox(height: 12),
          EditorField(
            key: const Key('final-volume-field'),
            controller: _volumeController,
            label: '최종 혼합 부피 (mL)',
            width: double.infinity,
            isNumeric: true,
            mustBePositive: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          const SizedBox(height: 20),
          const Text('처방 및 계산 기준', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: snoobiInk)),
          const SizedBox(height: 10),
          DropdownButtonFormField<DoseAmountUnit>(
            key: ValueKey('dose-unit-${_editorDoseAmountUnit?.name}'),
            initialValue: _editorDoseAmountUnit,
            decoration: editorDecoration('목표 유지용량 단위'),
            items: DoseAmountUnit.values.map((unit) => DropdownMenuItem(
              value: unit, child: Text(doseAmountUnitLabel(unit)),
            )).toList(),
            validator: (value) => value == null ? '용량 단위를 선택해 주세요.' : null,
            onChanged: (value) => refreshSheet(() {
              if (_editorDoseAmountUnit != value) {
                _minDoseController.clear();
                _maxDoseController.clear();
              }
              _editorDoseAmountUnit = value;
            }),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<bool>(
            key: ValueKey('weight-mode-$_editorUseWeight'),
            initialValue: _editorUseWeight,
            decoration: editorDecoration('체중 기준'),
            items: const [
              DropdownMenuItem(value: true, child: Text('체중 사용 (kg 기준)')),
              DropdownMenuItem(value: false, child: Text('체중 미사용')),
            ],
            validator: (value) => value == null ? '체중 사용 여부를 선택해 주세요.' : null,
            onChanged: (value) => refreshSheet(() {
              if (_editorUseWeight != value) {
                _minDoseController.clear();
                _maxDoseController.clear();
              }
              _editorUseWeight = value;
            }),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: ValueKey('time-mode-$_selectedTimeUnit'),
            initialValue: _selectedTimeUnit,
            decoration: editorDecoration('시간 기준'),
            items: const [
              DropdownMenuItem(value: 'min', child: Text('분당 (min)')),
              DropdownMenuItem(value: 'hr', child: Text('시간당 (hr)')),
              DropdownMenuItem(value: 'day', child: Text('일당 (day)')),
            ],
            validator: (value) => value == null ? '시간 기준을 선택해 주세요.' : null,
            onChanged: (value) => refreshSheet(() {
              if (_selectedTimeUnit != value) {
                _minDoseController.clear();
                _maxDoseController.clear();
              }
              _selectedTimeUnit = value;
            }),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: roundedDecoration(color: snoobiCream),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('계산식 미리보기', style: TextStyle(fontWeight: FontWeight.w800, color: snoobiInk)),
                const SizedBox(height: 8),
                Text(formula, key: const Key('formula-preview'), style: const TextStyle(height: 1.5, color: snoobiInk)),
                const SizedBox(height: 6),
                const Text('선택한 단위와 기준으로 환산식을 생성합니다. 직접 입력한 메모는 계산에 적용되지 않습니다.',
                    style: TextStyle(fontSize: 12, height: 1.5, color: snoobiMuted)),
              ],
            ),
          ),
          const SizedBox(height: 18),
          EditorField(
            controller: _rateIncrementController,
            label: '펌프 반올림 단위 (mL/hr)',
            width: double.infinity,
            isNumeric: true,
            mustBePositive: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          const SizedBox(height: 12),
          EditorField(
            controller: _minDoseController,
            label: '등록 최소 용량 (선택)',
            width: double.infinity,
            isOptional: true,
            isNumeric: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          const SizedBox(height: 12),
          EditorField(
            controller: _maxDoseController,
            label: '등록 최대 용량 (선택)',
            width: double.infinity,
            isOptional: true,
            isNumeric: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('search-aliases-field'),
            controller: _searchAliasesController,
            decoration: editorDecoration('추가 검색명 (선택)').copyWith(
              helperText: '쉼표로 구분해 상품명이나 성분명을 등록할 수 있습니다.',
              helperMaxLines: 2,
            ),
            maxLines: 2,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _noteController,
            maxLines: 4,
            decoration: editorDecoration('계산 근거 / 비고 (선택)').copyWith(
              helperText: '참고용 메모이며 실제 계산에는 위의 단위 설정이 적용됩니다.',
              helperMaxLines: 2,
            ),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            key: const Key('save-personal-preset-button'),
            onPressed: () async {
              final saved = await _savePreset(sheetContext);
              if (saved && sheetContext.mounted) onSaved();
            },
            icon: const Icon(Icons.save_outlined),
            label: Text(_isCreatingPreset ? '내 프리셋 저장' : '수정 저장'),
          ),
        ],
      ),
    );
  }
}
