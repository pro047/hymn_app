import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hymn_app/models/score_item.dart';
import 'package:hymn_app/theme/app_theme.dart';
import 'package:hymn_app/widgets/category_strip.dart';
import 'package:hymn_app/widgets/panel.dart';
import 'package:hymn_app/widgets/pill.dart';
import 'package:hymn_app/widgets/score_row.dart';
import 'package:hymn_app/widgets/soft_container.dart';

const _line = Color(0x14000000);
const _lineStrong = Color(0x21000000);

Future<void> _pump(WidgetTester tester, Widget child) {
  return tester.pumpWidget(
    MaterialApp(theme: AppTheme.light(), home: Scaffold(body: child)),
  );
}

BoxDecoration _containerDecoration(WidgetTester tester, Finder within) {
  final container = tester.widget<Container>(
    find.descendant(of: within, matching: find.byType(Container)).first,
  );
  return container.decoration! as BoxDecoration;
}

void _expectOutlined(BoxDecoration decoration, Color line, double radius) {
  expect(decoration.boxShadow, isNull);
  expect(decoration.color, const Color(0xFFFFFFFF));
  expect(decoration.border, Border.all(color: line, width: 1));
  expect(decoration.borderRadius, BorderRadius.circular(radius));
}

void _expectChip(
  WidgetTester tester,
  String label, {
  required bool selected,
  required double fontSize,
}) {
  final text = tester.widget<Text>(find.text(label));
  expect(
    text.style?.color,
    selected ? const Color(0xFF4A54B0) : const Color(0xFF46464E),
  );
  expect(text.style?.fontWeight, selected ? FontWeight.w500 : FontWeight.w400);
  expect(text.style?.fontSize, fontSize);

  final container = tester.widget<Container>(
    find.ancestor(of: find.text(label), matching: find.byType(Container)).first,
  );
  final decoration = container.decoration! as BoxDecoration;
  expect(decoration.color, selected ? const Color(0x175E6AD2) : isNull);
  expect(decoration.border, isNull);
  expect(decoration.borderRadius, BorderRadius.circular(6));
}

void main() {
  testWidgets('AC-5 FR-5 ScoreRow is outlined with a faint blank icon',
      (tester) async {
    await _pump(
      tester,
      const Panel(
        child: ScoreRow(
          item: ScoreItem(id: 'a', title: '빈 곡', subtitle: '', mood: ''),
        ),
      ),
    );

    final row = find.byType(ScoreRow);
    final panel = tester.widget<Material>(
      find
          .descendant(of: find.byType(Panel), matching: find.byType(Material))
          .first,
    );
    expect(panel.color, const Color(0xFFFFFFFF));
    expect(panel.elevation, 0);
    expect(panel.clipBehavior, Clip.antiAlias);
    expect(
      panel.shape,
      RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: _line, width: 1),
      ),
    );
    // The row itself draws no box; its only Container is the thumbnail.
    expect(find.descendant(of: row, matching: find.byType(Ink)), findsNothing);
    final thumbnail = tester.widget<Container>(
      find.descendant(of: row, matching: find.byType(Container)),
    );
    expect(
      (thumbnail.foregroundDecoration! as BoxDecoration).border,
      Border.all(color: _lineStrong, width: 1),
    );
    expect(
      _containerDecoration(tester, row).borderRadius,
      BorderRadius.circular(4),
    );
    expect(
      tester.widget<Icon>(find.byIcon(Icons.music_off_rounded)).color,
      const Color(0xFFA0A0A8),
    );
  });

  testWidgets('AC-5 SoftContainer is outlined', (tester) async {
    await _pump(tester, const SoftContainer(child: Text('x')));

    _expectOutlined(
      _containerDecoration(tester, find.byType(SoftContainer)),
      _line,
      8,
    );
  });

  testWidgets('AC-6 FR-8 CategoryStrip highlights only the selected month',
      (tester) async {
    await _pump(
      tester,
      CategoryStrip(
        labels: const ['1월', '2월'],
        selectedIndex: 1,
        onSelected: (_) {},
      ),
    );

    _expectChip(tester, '1월', selected: false, fontSize: 15);
    _expectChip(tester, '2월', selected: true, fontSize: 15);
  });

  testWidgets('AC-6 FR-8 Pill highlights only when active', (tester) async {
    await _pump(
      tester,
      const Row(
        children: [Pill(label: '1주차', isActive: true), Pill(label: '2주차')],
      ),
    );

    _expectChip(tester, '1주차', selected: true, fontSize: 13);
    _expectChip(tester, '2주차', selected: false, fontSize: 13);
  });
}
