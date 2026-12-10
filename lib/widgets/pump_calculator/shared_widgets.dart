import 'package:flutter/material.dart';

const snoobiSky = Color(0xFFF1F6FB);
const snoobiPaper = Colors.white;
const snoobiInk = Color(0xFF123053);
const snoobiCream = Color(0xFFEAF3FC);
const snoobiBlue = Color(0xFF1766A9);
const snoobiMuted = Color(0xFF53677E);
const snoobiBorder = Color(0xFFD2DFEC);

class SnoobiAsset {
  const SnoobiAsset._();

  static const dogMegaphone = 'app_assets/snoobi/dog_megaphone.png';
  static const catMagnifier = 'app_assets/snoobi/cat_magnifier.png';
  static const star = 'app_assets/snoobi/star.png';
  static const bubbles = 'app_assets/snoobi/bubbles.png';
  static const bubbleSingle = 'app_assets/snoobi/bubble_single.png';
}

class ThemedBoard extends StatelessWidget {
  const ThemedBoard({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: snoobiPaper,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: snoobiBorder),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
        child: child,
      ),
    );
  }
}

class CloudHeader extends StatelessWidget {
  const CloudHeader({
    required this.titleSize,
    this.subtitle,
    this.footer,
    super.key,
  });

  final double titleSize;
  final String? subtitle;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final compact = titleSize < 40;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: EdgeInsets.all(compact ? 14 : 20),
          decoration: BoxDecoration(
            color: snoobiInk,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.medical_services_outlined,
                      color: Color(0xFFB9DEFF), size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'CLINICAL TOOLS',
                      style: TextStyle(
                        color: Color(0xFFB9DEFF),
                        fontSize: 11,
                        letterSpacing: 1.4,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Drug Calculator',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: compact ? 25 : 30,
                  fontWeight: FontWeight.w800,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle ?? '약물 주입속도 계산기',
                style: const TextStyle(
                  color: Color(0xFFDCEEFF),
                  fontSize: 14,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        if (footer != null) ...[
          const SizedBox(height: 10),
          footer!,
        ],
      ],
    );
  }
}

class HandDrawnDivider extends StatelessWidget {
  const HandDrawnDivider({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 1,
      width: double.infinity,
      color: snoobiBorder,
      margin: const EdgeInsets.symmetric(vertical: 20),
    );
  }
}

class ScallopedCard extends StatelessWidget {
  const ScallopedCard({
    required this.child,
    this.color = snoobiCream,
    this.padding = const EdgeInsets.all(18),
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: snoobiBorder),
      ),
      child: child,
    );
  }
}

class CurrentDepartmentBox extends StatelessWidget {
  const CurrentDepartmentBox({
    required this.title,
    required this.onTap,
    super.key,
  });

  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: snoobiCream,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          constraints: const BoxConstraints(minHeight: 48),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: snoobiBorder),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '$title 선택 중',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    color: snoobiInk,
                  ),
                ),
              ),
              const Text('부서 변경',
                  style: TextStyle(fontSize: 12, color: snoobiMuted)),
              const SizedBox(width: 6),
              const Icon(Icons.swap_horiz_rounded, size: 18, color: snoobiInk),
            ],
          ),
        ),
      ),
    );
  }
}

class ResultBox extends StatelessWidget {
  const ResultBox({required this.value, required this.isWarning, super.key});

  final String value;
  final bool isWarning;

  @override
  Widget build(BuildContext context) {
    final isNumeric = double.tryParse(value)?.isFinite == true;
    final empty = value == '--';
    final background = isWarning
        ? const Color(0xFF832F23)
        : empty ? snoobiCream : snoobiInk;
    final foreground = empty && !isWarning ? snoobiInk : Colors.white;
    return Semantics(
      container: true,
      liveRegion: true,
      excludeSemantics: true,
      label: empty
          ? '주입속도 계산 대기'
          : '주입속도 ${isWarning ? '확인 필요 ' : ''}$value${isNumeric ? ' mL/hr' : ''}',
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(18, 17, 18, 20),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isWarning ? Icons.warning_amber_rounded : Icons.water_drop_outlined,
                  color: foreground,
                  size: 20,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    '계산된 주입속도',
                    style: TextStyle(
                      color: foreground,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: 10,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    fontSize: empty || isNumeric ? 40 : 23,
                    height: 1.1,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: foreground,
                  ),
                ),
                if (empty || isNumeric)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(
                      'mL/hr',
                      style: TextStyle(
                        color: foreground,
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class EditorField extends StatelessWidget {
  const EditorField({
    required this.controller,
    required this.label,
    required this.width,
    this.isOptional = false,
    this.isNumeric = false,
    this.mustBePositive = false,
    this.keyboardType,
    super.key,
  });

  final TextEditingController controller;
  final String label;
  final double width;
  final bool isOptional;
  final bool isNumeric;
  final bool mustBePositive;
  final TextInputType? keyboardType;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        validator: (value) {
          if (value == null) return isOptional ? null : '$label 입력';
          if (value.trim().isEmpty) return isOptional ? null : '$label 입력';
          if (isNumeric) {
            final parsed = double.tryParse(value.trim());
            if (parsed == null || !parsed.isFinite) {
              return '유한한 숫자만 입력해 주세요.';
            }
            if (mustBePositive && parsed <= 0) {
              return '0보다 큰 숫자를 입력해 주세요.';
            }
          }
          return null;
        },
        decoration: editorDecoration(label),
      ),
    );
  }
}

InputDecoration rowDecoration({String? hint}) {
  return InputDecoration(
    hintText: hint,
    filled: true,
    fillColor: Colors.white,
    isDense: true,
    hintStyle: const TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w400,
      color: snoobiMuted,
    ),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
    border: roundedInputBorder(),
    enabledBorder: roundedInputBorder(),
    focusedBorder: roundedInputBorder(color: snoobiBlue, width: 2),
    errorMaxLines: 3,
  );
}

InputDecoration editorDecoration(String label) {
  return InputDecoration(
    labelText: label,
    filled: true,
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
    border: roundedInputBorder(radius: 10),
    enabledBorder: roundedInputBorder(radius: 10),
    focusedBorder: roundedInputBorder(
      color: snoobiBlue,
      radius: 10,
      width: 2.2,
    ),
  );
}

OutlineInputBorder roundedInputBorder({
  Color color = snoobiBorder,
  double radius = 10,
  double width = 1.2,
}) {
  return OutlineInputBorder(
    borderRadius: BorderRadius.circular(radius),
    borderSide: BorderSide(color: color, width: width),
  );
}

BoxDecoration roundedDecoration({required Color color, double radius = 12}) {
  return BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: snoobiBorder),
  );
}
