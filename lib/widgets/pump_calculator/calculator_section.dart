import 'package:flutter/material.dart';

import '../../data/drug_names.dart';
import '../../models/drug_preset.dart';
import '../../services/pump_calculator.dart';
import '../../utils/pump_calculator_text.dart';
import 'shared_widgets.dart';

class CalculatorSection extends StatelessWidget {
  const CalculatorSection({
    required this.selectedPresetId,
    required this.selectedPreset,
    required this.personalPresets,
    required this.presetGroupLabels,
    required this.doseController,
    required this.weightController,
    required this.resultValue,
    required this.resultDetail,
    required this.resultError,
    required this.resultDoseWarning,
    required this.calculatorFormKey,
    required this.presetSearchController,
    required this.presetSearchQuery,
    required this.presetSearchResults,
    required this.showPresetSearchResults,
    required this.onPresetSearchTap,
    required this.onPresetSearchChanged,
    required this.onPresetSearchSelected,
    required this.onClearPresetSearch,
    this.onOpenQuest,
    required this.onStartNewPatient,
    required this.onOpenSettings,
    required this.onDoseChanged,
    required this.onWeightChanged,
    super.key,
  });

  final String? selectedPresetId;
  final DrugPreset? selectedPreset;
  final List<DrugPreset> personalPresets;
  final Map<String, String> presetGroupLabels;
  final TextEditingController doseController;
  final TextEditingController weightController;
  final String resultValue;
  final String resultDetail;
  final bool resultError;
  final bool resultDoseWarning;
  final GlobalKey<FormState> calculatorFormKey;
  final TextEditingController presetSearchController;
  final String presetSearchQuery;
  final List<DrugPreset> presetSearchResults;
  final bool showPresetSearchResults;
  final VoidCallback onPresetSearchTap;
  final ValueChanged<String> onPresetSearchChanged;
  final ValueChanged<String> onPresetSearchSelected;
  final VoidCallback onClearPresetSearch;
  final VoidCallback? onOpenQuest;
  final VoidCallback onStartNewPatient;
  final VoidCallback onOpenSettings;
  final VoidCallback onDoseChanged;
  final VoidCallback onWeightChanged;

  @override
  Widget build(BuildContext context) {
    final preset = selectedPreset;
    final isPersonal = preset != null &&
        personalPresets.any((item) => item.id == preset.id);
    final explicitMixLine = preset?.note.split('\n').any(
          (line) => line.trimLeft().toLowerCase().startsWith('mix'),
        ) ?? false;
    final mixLine = preset == null
        ? '-'
        : preset.mixFluid.trim().isNotEmpty
            ? preset.mixFluid
            : !isPersonal || explicitMixLine
                ? extractMixLine(preset.note, preset.name)
                : '-';
    final formulaText = preset != null && validatePreset(preset) == null
        ? '처방용량 × ${preset.useWeight ? '체중 × ' : ''}'
            '${timeUnitFactorLabelForPreset(preset)} × '
            '${formatNumber(preset.volumeMl)} mL ÷ ${formulaDrugAmount(preset)}'
        : '단위와 프리셋 설정을 확인해 주세요.';

    final inputPanel = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionTitle('약물 선택'),
        const SizedBox(height: 10),
        Semantics(
          textField: true,
          label: '상품명 또는 성분명으로 약물 검색 및 선택',
          child: TextField(
            key: const Key('preset-search-field'),
            controller: presetSearchController,
            onTap: onPresetSearchTap,
            textInputAction: TextInputAction.search,
            autocorrect: false,
            onChanged: onPresetSearchChanged,
            onSubmitted: (_) {
              if (presetSearchResults.length == 1) {
                onPresetSearchSelected(presetSearchResults.first.id);
              }
            },
            decoration: rowDecoration(hint: '상품명 또는 성분명 검색').copyWith(
              prefixIcon: const Icon(Icons.search_rounded, color: snoobiBlue),
              suffixIcon: showPresetSearchResults ||
                      presetSearchQuery.trim().isNotEmpty
                  ? IconButton(
                      tooltip: '약물 목록 닫기',
                      onPressed: onClearPresetSearch,
                      icon: const Icon(Icons.close_rounded),
                    )
                  : const Icon(Icons.expand_more_rounded, color: snoobiMuted),
            ),
          ),
        ),
        if (showPresetSearchResults) ...[
          const SizedBox(height: 8),
          _PresetSearchResults(
            results: presetSearchResults,
            groupLabels: presetGroupLabels,
            selectedPresetId: selectedPresetId,
            onSelected: onPresetSearchSelected,
          ),
        ],
        const SizedBox(height: 10),
        if (preset == null)
          const _MedicationRequiredBanner()
        else
          _SelectedMedicationCard(
            preset: preset,
            groupLabel: presetGroupLabels[preset.id] ?? 'MICU 프리셋',
          ),
        const SizedBox(height: 22),
        const _SectionTitle('처방 입력'),
        const SizedBox(height: 12),
        _OrderFields(
          preset: preset,
          doseController: doseController,
          weightController: weightController,
          onDoseChanged: onDoseChanged,
          onWeightChanged: onWeightChanged,
        ),
      ],
    );

    final outputPanel = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ResultBox(
          value: resultValue,
          isWarning: resultDoseWarning || resultError,
        ),
        if (resultDetail.trim().isNotEmpty) ...[
          const SizedBox(height: 8),
          ResultStatusBanner(
            key: const Key('result-status-banner'),
            message: resultDetail,
            isWarning: resultDoseWarning || resultError,
          ),
        ],
        if (preset != null) ...[
          const SizedBox(height: 14),
          _NoteBoard(
            mixLine: mixLine,
            rangeText: _rangeLabel(preset),
            formulaText: formulaText,
            additionalNote:
                isPersonal ? preset.note : extractAdditionalNote(preset.note),
          ),
        ],
        const Padding(
          padding: EdgeInsets.only(top: 14),
          child: Text(
            '검토용 계산 보조 도구입니다. 병원의 임상 검증 전 실제 환자 투여에 사용하지 마세요.',
            style: TextStyle(fontSize: 13, height: 1.5, color: snoobiMuted),
          ),
        ),
      ],
    );

    final actions = Wrap(
      spacing: 4,
      runSpacing: 2,
      children: [
        TextButton.icon(
          key: const Key('open-settings-button'),
          onPressed: onOpenSettings,
          icon: const Icon(Icons.bookmarks_outlined, size: 18),
          label: const Text('프리셋 보기'),
        ),
        TextButton.icon(
          key: const Key('new-patient-button'),
          onPressed: onStartNewPatient,
          icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
          label: const Text('새 환자 시작'),
        ),
      ],
    );

    return ThemedBoard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(builder: (context, constraints) {
            final identity = Semantics(
              header: true,
              child: const Row(
                children: [
                  CircleAvatar(
                    backgroundColor: snoobiInk,
                    foregroundColor: Colors.white,
                    radius: 23,
                    child: Icon(Icons.medical_services_outlined, size: 23),
                  ),
                  SizedBox(width: 12),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Drug Calculator',
                          style: TextStyle(
                            color: snoobiBlue,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '쫀득계산기',
                          style: TextStyle(
                            color: snoobiInk,
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
            if (constraints.maxWidth >= 640 &&
                MediaQuery.textScalerOf(context).scale(16) <= 20) {
              return Row(children: [Expanded(child: identity), actions]);
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [identity, const SizedBox(height: 6), actions],
            );
          }),
          const HandDrawnDivider(),
          Form(
            key: calculatorFormKey,
            child: LayoutBuilder(builder: (context, constraints) {
              final wide = constraints.maxWidth >= 730 &&
                  MediaQuery.textScalerOf(context).scale(16) <= 20;
              if (wide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 11, child: inputPanel),
                    const SizedBox(width: 28),
                    Expanded(flex: 9, child: outputPanel),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [inputPanel, const SizedBox(height: 22), outputPanel],
              );
            }),
          ),
          const HandDrawnDivider(),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            children: [
              const Text(
                '문의 13668 노지인',
                style: TextStyle(fontSize: 13, color: snoobiMuted),
              ),
              if (onOpenQuest != null)
                TextButton.icon(
                  key: const Key('open-quest-button'),
                  onPressed: onOpenQuest,
                  icon: const Icon(Icons.sports_esports_outlined, size: 19),
                  label: const Text('MICU Quest 연습하기'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w800,
          color: snoobiInk,
        ),
      ),
    );
  }
}

class _OrderFields extends StatelessWidget {
  const _OrderFields({
    required this.preset,
    required this.doseController,
    required this.weightController,
    required this.onDoseChanged,
    required this.onWeightChanged,
  });

  final DrugPreset? preset;
  final TextEditingController doseController;
  final TextEditingController weightController;
  final VoidCallback onDoseChanged;
  final VoidCallback onWeightChanged;

  @override
  Widget build(BuildContext context) {
    final useWeight = preset?.useWeight == true;
    final dose = TextFormField(
      key: const Key('dose-field'),
      controller: doseController,
      enabled: preset != null,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textInputAction: useWeight ? TextInputAction.next : TextInputAction.done,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      decoration: rowDecoration(hint: '용량 입력').copyWith(
        labelText: '목표 유지용량',
        floatingLabelBehavior: FloatingLabelBehavior.always,
        suffixText: preset?.doseUnit,
      ),
      validator: preset == null
          ? null
          : (value) => _validatePositiveNumber(value, '목표 유지용량'),
      onChanged: (_) => onDoseChanged(),
    );
    final unusedWeight = preset != null && !useWeight;
    final weight = KeyedSubtree(
      key: ValueKey(unusedWeight),
      child: TextFormField(
        key: const Key('weight-field'),
        controller: unusedWeight ? null : weightController,
        enabled: useWeight,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textInputAction: TextInputAction.done,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        decoration: rowDecoration(hint: unusedWeight ? '체중 미사용' : '체중 입력')
            .copyWith(
          labelText: '환자 체중',
          floatingLabelBehavior: FloatingLabelBehavior.always,
          suffixText: unusedWeight ? null : 'kg',
          helperText: useWeight && weightController.text.trim().isNotEmpty
              ? '환자 변경 시 ‘새 환자 시작’'
              : null,
          helperMaxLines: 2,
        ),
        validator: useWeight
            ? (value) => _validatePositiveNumber(value, '체중')
            : null,
        onChanged: (_) => onWeightChanged(),
      ),
    );
    return LayoutBuilder(builder: (context, constraints) {
      if (constraints.maxWidth >= 430 &&
          MediaQuery.textScalerOf(context).scale(16) <= 18) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 3, child: dose),
            const SizedBox(width: 12),
            Expanded(flex: 2, child: weight),
          ],
        );
      }
      return Column(children: [dose, const SizedBox(height: 14), weight]);
    });
  }
}

String _rangeLabel(DrugPreset preset) {
  final low = preset.minDose;
  final high = preset.maxDose;
  if (low == null && high == null) return '미등록';
  if (low == null) return '${formatOptionalDose(high, preset.doseUnit)} 이하';
  if (high == null) return '${formatOptionalDose(low, preset.doseUnit)} 이상';
  return '${formatNumber(low)} ~ ${formatOptionalDose(high, preset.doseUnit)}';
}

String? _validatePositiveNumber(String? value, String label) {
  final text = value?.trim() ?? '';
  if (text.isEmpty) return '$label을 입력해 주세요.';
  final parsed = double.tryParse(text);
  if (parsed == null || !parsed.isFinite) return '숫자만 입력해 주세요.';
  if (parsed <= 0) return '0보다 큰 숫자를 입력해 주세요.';
  return null;
}

class _MedicationRequiredBanner extends StatelessWidget {
  const _MedicationRequiredBanner();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '약물이 선택되지 않았습니다',
      child: Container(
        key: const Key('medication-required-banner'),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: roundedDecoration(color: snoobiCream),
        child: const Row(
          children: [
            Icon(Icons.info_outline_rounded, size: 21, color: snoobiInk),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                '검색 결과에서 실제 처방과 농도가 같은 약물을 선택해 주세요.',
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                  color: snoobiInk,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SelectedMedicationCard extends StatelessWidget {
  const _SelectedMedicationCard({required this.preset, required this.groupLabel});

  final DrugPreset preset;
  final String groupLabel;

  @override
  Widget build(BuildContext context) {
    final summary = reservoirSummary(
      drugAmount: preset.drugAmount,
      drugUnit: preset.drugUnit,
      volumeMl: preset.volumeMl,
      doseUnit: preset.doseUnit,
    );
    final drugUnit = parseDrugAmountUnit(preset.drugUnit);
    final doseUnit = parseDoseAmountUnit(preset.doseUnit);
    String? concentration;
    if (drugUnit != null && doseUnit != null && validatePreset(preset) == null) {
      final amount = convertDrugAmountToDoseUnit(
        amount: preset.drugAmount,
        from: drugUnit,
        to: doseUnit,
      );
      final perMl = amount / preset.volumeMl;
      if (isFinitePositive(perMl)) {
        concentration =
            '${formatCalculatedValue(perMl)} ${doseAmountUnitLabel(doseUnit)}/mL';
      }
    }
    return Semantics(
      container: true,
      label: '선택 약물 ${preset.name}, $summary',
      child: Container(
        key: const Key('selected-medication-card'),
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: roundedDecoration(color: const Color(0xFFF1F6FB)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '선택 약물 · $groupLabel',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: Color(0xFF52606D),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              presetDropdownLabel(preset.name),
              style: const TextStyle(
                fontSize: 18,
                height: 1.4,
                fontWeight: FontWeight.w800,
                color: snoobiInk,
              ),
            ),
            _DrugAlternateNames(preset: preset),
            const SizedBox(height: 10),
            const Text(
              '총 약물량 / 최종 부피',
              style: TextStyle(fontSize: 13, color: snoobiMuted),
            ),
            Text(
              '${formatReservoirAmount(preset.drugAmount, preset.drugUnit)} / '
              '${formatNumber(preset.volumeMl)} mL',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: snoobiInk,
              ),
            ),
            if (concentration != null) ...[
              const SizedBox(height: 4),
              Text(
                '농도  $concentration',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: snoobiBlue,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class ResultStatusBanner extends StatelessWidget {
  const ResultStatusBanner({
    required this.message,
    required this.isWarning,
    super.key,
  });

  final String message;
  final bool isWarning;

  @override
  Widget build(BuildContext context) {
    final color = isWarning ? const Color(0xFFC12828) : snoobiBlue;
    final background =
        isWarning ? const Color(0xFFFFE9E7) : const Color(0xFFE8F7FF);

    return Semantics(
      liveRegion: true,
      label: isWarning ? '계산 경고: $message' : '계산 안내: $message',
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color, width: 1.6),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              isWarning
                  ? Icons.warning_amber_rounded
                  : Icons.info_outline_rounded,
              size: 21,
              color: color,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.4,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PresetSearchResults extends StatelessWidget {
  const _PresetSearchResults({
    required this.results,
    required this.groupLabels,
    required this.selectedPresetId,
    required this.onSelected,
  });

  final List<DrugPreset> results;
  final Map<String, String> groupLabels;
  final String? selectedPresetId;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: snoobiPaper,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: snoobiBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            results.isEmpty ? '검색 결과가 없어요' : '검색 결과 ${results.length}개',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: snoobiInk,
            ),
          ),
          if (results.isEmpty) ...[
            const SizedBox(height: 6),
            const Text(
              '이 부서에 등록된 상품명·성분명으로 다시 검색해 보세요.',
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                fontWeight: FontWeight.w400,
                color: snoobiMuted,
              ),
            ),
          ] else ...[
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 360),
              child: ListView.separated(
                key: const Key('preset-results-list'),
                primary: false,
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                itemCount: results.length,
                separatorBuilder: (_, __) => const Divider(color: snoobiBorder, height: 1),
                itemBuilder: (context, index) {
                  final preset = results[index];
                  return _PresetSearchResultTile(
                    preset: preset,
                    groupLabel: groupLabels[preset.id] ?? 'MICU 프리셋',
                    selected: preset.id == selectedPresetId,
                    onTap: () => onSelected(preset.id),
                  );
                },
              ),
            ),
            if (results.length > 3)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text(
                  '아래로 스크롤해 다른 프리셋을 확인하세요.',
                  style:
                      TextStyle(fontSize: 12, height: 1.4, color: snoobiMuted),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _PresetSearchResultTile extends StatelessWidget {
  const _PresetSearchResultTile({
    required this.preset,
    required this.groupLabel,
    required this.selected,
    required this.onTap,
  });

  final DrugPreset preset;
  final String groupLabel;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      key: ValueKey('preset-search-result-${preset.id}'),
      color: selected ? snoobiCream : Colors.white,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      presetDropdownLabel(preset.name),
                      style: const TextStyle(
                        fontSize: 16,
                        height: 1.4,
                        fontWeight: FontWeight.w800,
                        color: snoobiInk,
                      ),
                    ),
                    Text(groupLabel, style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600, color: snoobiBlue,
                    )),
                    _DrugAlternateNames(preset: preset),
                    const SizedBox(height: 8),
                    Text(
                      reservoirSummary(
                        drugAmount: preset.drugAmount,
                        drugUnit: preset.drugUnit,
                        volumeMl: preset.volumeMl,
                        doseUnit: preset.doseUnit,
                      ),
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF52606D),
                      ),
                    ),
                  ],
                ),
              ),
              if (selected)
                const Icon(
                  Icons.check_circle_rounded,
                  color: Color(0xFF0F6784),
                  size: 20,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DrugAlternateNames extends StatelessWidget {
  const _DrugAlternateNames({required this.preset});

  final DrugPreset preset;

  @override
  Widget build(BuildContext context) {
    final names = namesForDrug(preset.name);
    final labels = <String>[
      if (names != null) names.description,
      if (names != null)
        ...names.brands.where((name) => RegExp(r'[가-힣]').hasMatch(name)),
      ...preset.searchAliases,
    ];
    if (labels.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        labels.join(' · '),
        style: const TextStyle(
          fontSize: 13,
          height: 1.5,
          fontWeight: FontWeight.w400,
          color: snoobiMuted,
        ),
      ),
    );
  }
}

class _NoteBoard extends StatelessWidget {
  const _NoteBoard({
    required this.mixLine,
    required this.rangeText,
    required this.formulaText,
    required this.additionalNote,
  });

  final String mixLine;
  final String rangeText;
  final String formulaText;
  final String additionalNote;

  @override
  Widget build(BuildContext context) {
    final hasAdditionalNote = additionalNote.trim().isNotEmpty;

    return Container(
      width: double.infinity,
      child: ScallopedCard(
        color: const Color(0xFFF7FAFD),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (mixLine.isNotEmpty && mixLine != '-') ...[
              _InfoLine(label: '희석 정보', value: mixLine),
              const SizedBox(height: 12),
            ],
            _InfoLine(label: '프리셋 등록 범위', value: rangeText),
            const SizedBox(height: 6),
            Theme(
              data:
                  Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                key: const Key('calculation-details-tile'),
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 2),
                title: const Text(
                  '계산 근거 및 주석 보기',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: snoobiInk,
                  ),
                ),
                children: [
                  _InfoLine(label: '공식', value: formulaText),
                  if (hasAdditionalNote) ...[
                    const SizedBox(height: 12),
                    _InfoLine(label: '주석', value: additionalNote),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            height: 1.4,
            fontWeight: FontWeight.w700,
            color: snoobiInk,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          value,
          style: const TextStyle(
            fontSize: 14,
            height: 1.6,
            fontWeight: FontWeight.w400,
            color: snoobiInk,
          ),
        ),
      ],
    );
  }
}
