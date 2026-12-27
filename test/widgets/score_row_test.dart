import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hymn_app/models/score_item.dart';
import 'package:hymn_app/theme/app_theme.dart';
import 'package:hymn_app/widgets/score_row.dart';

ScoreItem _item(String title, {String? downloadUrl, String? fileUrl}) =>
    ScoreItem(
      id: title,
      title: title,
      subtitle: '12월 3주차',
      mood: '',
      downloadUrl: downloadUrl,
      fileUrl: fileUrl,
    );

Future<void> _pumpRow(
  WidgetTester tester,
  ScoreItem item,
  VoidCallback onTap,
) {
  return tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(body: ScoreRow(item: item, onTap: onTap)),
    ),
  );
}

void main() {
  test('blankScoreLabel is "악보 없음" (D:348)', () {
    expect(blankScoreLabel, '악보 없음');
  });

  // AC-10: a blank slot is listed with its title and "악보 없음".
  testWidgets('AC-10 a blank row shows its title and 악보 없음', (tester) async {
    await _pumpRow(tester, _item('빈 자리 곡'), () {});

    expect(find.text('빈 자리 곡'), findsOneWidget);
    expect(find.text('악보 없음'), findsOneWidget);
    expect(find.byIcon(Icons.music_off_rounded), findsOneWidget);
  });

  testWidgets('AC-10 empty-string urls also count as blank', (tester) async {
    await _pumpRow(tester, _item('빈 문자열', downloadUrl: '', fileUrl: ''), () {});

    expect(find.text('악보 없음'), findsOneWidget);
  });

  testWidgets('AC-10 a normal row has no 악보 없음', (tester) async {
    await _pumpRow(tester, _item('일반 곡', downloadUrl: 'scores/a.png'), () {});

    expect(find.text('일반 곡'), findsOneWidget);
    expect(find.text('악보 없음'), findsNothing);
    expect(find.byIcon(Icons.music_off_rounded), findsNothing);
  });

  testWidgets('AC-10 download="" with a file_url is not blank', (tester) async {
    await _pumpRow(
      tester,
      _item('예전 곡', downloadUrl: '', fileUrl: 'scores/f.png'),
      () {},
    );

    expect(find.text('악보 없음'), findsNothing);
  });

  // AC-11: tapping a blank slot does nothing.
  testWidgets('AC-11 tapping a blank row never calls onTap', (tester) async {
    var taps = 0;
    await _pumpRow(tester, _item('빈 자리 곡'), () => taps++);

    await tester.tap(find.text('빈 자리 곡'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('악보 없음'));
    await tester.pumpAndSettle();

    expect(taps, 0);
  });

  testWidgets('AC-11 tapping a normal row calls onTap once', (tester) async {
    var taps = 0;
    await _pumpRow(
      tester,
      _item('일반 곡', downloadUrl: 'scores/a.png'),
      () => taps++,
    );

    await tester.tap(find.text('일반 곡'));
    await tester.pumpAndSettle();

    expect(taps, 1);
  });

  testWidgets('A8 a failed thumbnail is a faint icon without text',
      (tester) async {
    await _pumpRow(tester, _item('일반 곡', downloadUrl: 'scores/a.png'), () {});
    await tester.pumpAndSettle();

    final icon =
        tester.widget<Icon>(find.byIcon(Icons.broken_image_outlined));
    expect(icon.color, AppColors.faint);
    expect(find.text('이미지 로딩 실패'), findsNothing);
  });
}
