import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/default_presets.dart' as preset_data;
import 'models/drug_preset.dart';
import 'services/drug_search.dart';
import 'services/pump_calculator.dart';
import 'services/preset_storage.dart';
import 'utils/pump_calculator_text.dart';
import 'widgets/pump_calculator/calculator_section.dart';
import 'widgets/pump_calculator/layout_constants.dart';
import 'widgets/pump_calculator/shared_widgets.dart';

const storageKey = 'icu_infusion_presets_by_department_v3';
const selectedDepartmentKey = 'icu_selected_department_v2';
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
      title: 'MICU Calculator',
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

  void _populateEditor(DrugPreset? preset, {bool copy = false}) {
    _editingPresetId = copy ? null : preset?.id;
    _nameController.text = preset == null
        ? ''
        : copy
            ? '${preset.name} (내 프리셋)'
            : preset.name;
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
              '계산값 ${formatNumber(rate)} mL/hr가 펌프 반올림 단위보다 작아 0 mL/hr가 됩니다. 농도와 펌프 단위를 확인해 주세요.';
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
      final rangeWarning = targetRangeWarning ??
          (deliveredRangeWarning == null
              ? null
              : '펌프 반올림 후 예상 용량 ${formatNumber(deliveredDose)} ${preset.doseUnit}: $deliveredRangeWarning');

      setState(() {
        _resultValue = formatCalculatedRate(roundedRate, preset);
        _resultDetail = rangeWarning == null
            ? '원계산 ${formatNumber(rate)} mL/hr를 펌프 단위 '
                '${formatNumber(preset.rateIncrementMlPerHr)} mL/hr로 반올림한 결과입니다.'
            : '권장 범위 밖입니다. $rangeWarning 처방과 약물 설정을 다시 확인해 주세요.';
        _resultError = rangeWarning != null;
        _resultDoseWarning = rangeWarning != null;
      });
    } on CalculationInputException catch (error) {
      setState(() {
        _resultValue = '단위 확인';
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
    if (_currentPresets.any((item) =>
        item.id != _editingPresetId &&
        item.name.trim().toLowerCase() == presetName.toLowerCase())) {
      _showSnackBar('기존 이름과 구별되는 프리셋 이름을 입력해 주세요.');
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
      message: '직접 만들거나 복제한 프리셋을 모두 삭제할까요? 기존 MICU 약물은 유지됩니다.',
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _presetsByDepartment[_departmentId] =
          _bundledPresets.map((preset) => preset.copy()).toList();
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
    var editorOpen = false;
    var query = '';
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: snoobiPaper,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, refreshSheet) {
          void openEditor(DrugPreset? preset, {bool copy = false}) {
            _populateEditor(preset, copy: copy);
            refreshSheet(() => editorOpen = true);
          }

          void showList() {
            refreshSheet(() => editorOpen = false);
          }

          final personal = searchDrugPresets(_personalPresets, query);
          final micu = searchDrugPresets(_micuPresets, query);
          return FractionallySizedBox(
            heightFactor: 0.94,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
                  child: Row(
                    children: [
                      if (editorOpen)
                        IconButton(
                          tooltip: '프리셋 목록으로',
                          onPressed: showList,
                          icon: const Icon(Icons.arrow_back_rounded),
                        ),
                      Expanded(
                        child: Text(
                          editorOpen
                              ? (_isCreatingPreset ? '새 프리셋 작성' : '내 프리셋 수정')
                              : '프리셋 목록',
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
                    key: ValueKey(editorOpen),
                    padding: EdgeInsets.fromLTRB(
                        16, 16, 16, 24 + MediaQuery.viewInsetsOf(context).bottom),
                    child: editorOpen
                        ? _buildPresetEditor(
                            sheetContext: sheetContext,
                            refreshSheet: refreshSheet,
                            onSaved: showList,
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                '기존 MICU 프리셋과 내가 저장한 프리셋을 선택하거나 관리할 수 있습니다.',
                                style: TextStyle(color: snoobiMuted, height: 1.5),
                              ),
                              const SizedBox(height: 12),
                              FilledButton.icon(
                                key: const Key('new-preset-button'),
                                onPressed: () => openEditor(null),
                                icon: const Icon(Icons.add_rounded),
                                label: const Text('새 프리셋 직접 작성'),
                              ),
                              if (_selectedPreset != null)
                                OutlinedButton.icon(
                                  key: const Key('copy-preset-button'),
                                  onPressed: () => openEditor(_selectedPreset, copy: true),
                                  icon: const Icon(Icons.content_copy_rounded),
                                  label: const Text('현재 선택 약물 복제'),
                                ),
                              const SizedBox(height: 12),
                              TextFormField(
                                initialValue: query,
                                key: const Key('preset-library-search'),
                                decoration: rowDecoration(hint: '프리셋 이름 또는 약물 검색')
                                    .copyWith(prefixIcon: const Icon(Icons.search_rounded)),
                                onChanged: (value) => refreshSheet(() => query = value),
                              ),
                              const SizedBox(height: 18),
                              _presetGroupHeading('내 프리셋', personal.length),
                              const SizedBox(height: 6),
                              const Text(
                                '이 브라우저의 현재 기기에만 저장됩니다. 환자 체중과 용량은 저장하지 않습니다.',
                                style: TextStyle(color: snoobiMuted, fontSize: 12, height: 1.5),
                              ),
                              if (personal.isEmpty)
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 14),
                                  child: Text('저장된 프리셋이 없습니다. 기존 약물을 복제하거나 직접 작성하세요.'),
                                )
                              else
                                for (final preset in personal)
                                  _presetLibraryTile(
                                    preset,
                                    onSelect: () {
                                      _changeSelectedPreset(preset.id);
                                      Navigator.pop(sheetContext);
                                    },
                                    onCopy: () => openEditor(preset, copy: true),
                                    onEdit: () => openEditor(preset),
                                    onDelete: () async {
                                      await _deletePersonalPreset(preset);
                                      if (sheetContext.mounted) refreshSheet(() {});
                                    },
                                  ),
                              const SizedBox(height: 20),
                              _presetGroupHeading('MICU 기존 프리셋', micu.length),
                              const SizedBox(height: 6),
                              const Text(
                                '약물명을 누르면 계산에 사용하고, 복제를 누르면 개인 설정을 만들 수 있습니다.',
                                style: TextStyle(color: snoobiMuted, fontSize: 12, height: 1.5),
                              ),
                              for (final preset in micu)
                                _presetLibraryTile(
                                  preset,
                                  onSelect: () {
                                    _changeSelectedPreset(preset.id);
                                    Navigator.pop(sheetContext);
                                  },
                                  onCopy: () => openEditor(preset, copy: true),
                                ),
                              if (micu.isEmpty)
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 14),
                                  child: Text('일치하는 약물이 없습니다.'),
                                ),
                              if (_personalPresets.isNotEmpty) ...[
                                const SizedBox(height: 18),
                                OutlinedButton.icon(
                                  key: const Key('reset-presets-button'),
                                  onPressed: () async {
                                    await _resetPersonalPresets();
                                    if (sheetContext.mounted) refreshSheet(() {});
                                  },
                                  icon: const Icon(Icons.restore_rounded),
                                  label: const Text('내 프리셋 초기화'),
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

  Widget _presetGroupHeading(String title, int count) => Text(
        '$title · $count개',
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: snoobiInk),
      );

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
          const Text('약물과 희석액', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: snoobiInk)),
          const SizedBox(height: 6),
          const Text('복제한 경우 기존 설정과 메모가 유지됩니다. 변경한 농도·단위 및 등록 범위를 확인하세요.',
              style: TextStyle(fontSize: 12, height: 1.5, color: snoobiMuted)),
          const SizedBox(height: 10),
          EditorField(
            key: const Key('preset-name-field'),
            controller: _nameController,
            label: '약물명 / 프리셋 이름',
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
