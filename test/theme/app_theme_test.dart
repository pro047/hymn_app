import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hymn_app/data/api_client.dart';
import 'package:hymn_app/data/team_api.dart';
import 'package:hymn_app/models/score_item.dart';
import 'package:hymn_app/screens/join_team_screen.dart';
import 'package:hymn_app/screens/score_pager_screen.dart';
import 'package:hymn_app/theme/app_theme.dart';

import '../support/fake_token_storage.dart';

void _expectStyle(TextStyle? style, double size, FontWeight weight, Color color) {
  expect(style?.fontSize, size);
  expect(style?.fontWeight, weight);
  expect(style?.color, color);
  expect(style?.fontFamily, 'Pretendard');
}

/// The style the title is actually painted with.
void _expectAppBarTitle(WidgetTester tester, String title) {
  final paragraph = tester.widget<RichText>(
    find.descendant(
      of: find.descendant(of: find.byType(AppBar), matching: find.text(title)),
      matching: find.byType(RichText),
    ),
  );
  _expectStyle(
    paragraph.text.style,
    15,
    FontWeight.w500,
    const Color(0xFF1A1A1E),
  );
}

void main() {
  test('AC-1 AppColors match the FR-1 table', () {
    expect(AppColors.ink, const Color(0xFF1A1A1E));
    expect(AppColors.inkSub, const Color(0xFF46464E));
    expect(AppColors.muted, const Color(0xFF6C6C75));
    expect(AppColors.faint, const Color(0xFFA0A0A8));
    expect(AppColors.surface, const Color(0xFFF3F3F4));
    expect(AppColors.card, const Color(0xFFFFFFFF));
    expect(AppColors.cardTint, const Color(0xFFF8F8F9));
    expect(AppColors.line, const Color(0x14000000));
    expect(AppColors.lineStrong, const Color(0x21000000));
    expect(AppColors.accent, const Color(0xFF5E6AD2));
    expect(AppColors.accentInk, const Color(0xFF4A54B0));
    expect(AppColors.selected, const Color(0x175E6AD2));
    expect(AppColors.danger, const Color(0xFFB42318));
  });

  test('AC-2 text styles match the FR-2 table in Pretendard', () {
    const ink = Color(0xFF1A1A1E);
    const muted = Color(0xFF6C6C75);
    final text = AppTheme.light().textTheme;

    _expectStyle(text.headlineLarge, 20, FontWeight.w500, ink);
    _expectStyle(text.headlineSmall, 20, FontWeight.w500, ink);
    _expectStyle(text.titleMedium, 15, FontWeight.w500, ink);
    _expectStyle(text.bodyMedium, 15, FontWeight.w400, ink);
    _expectStyle(text.bodySmall, 13, FontWeight.w400, muted);
  });

  test('AC-3 ColorScheme uses the tokens', () {
    final scheme = AppTheme.light().colorScheme;

    expect(scheme.primary, const Color(0xFF5E6AD2));
    expect(scheme.onPrimary, const Color(0xFFFFFFFF));
    expect(scheme.surface, const Color(0xFFF3F3F4));
    expect(scheme.onSurface, const Color(0xFF1A1A1E));
    expect(scheme.error, const Color(0xFFB42318));
  });

  testWidgets('AC-4 FilledButton is accent, white text, radius 6, height 44',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Center(
            child: FilledButton(onPressed: () {}, child: const Text('확인')),
          ),
        ),
      ),
    );

    final materialFinder = find.descendant(
      of: find.byType(FilledButton),
      matching: find.byType(Material),
    );
    final material = tester.widget<Material>(materialFinder);
    expect(material.color, const Color(0xFF5E6AD2));
    expect(material.textStyle?.color, const Color(0xFFFFFFFF));
    expect(
      (material.shape! as RoundedRectangleBorder).borderRadius,
      BorderRadius.circular(6),
    );
    expect(tester.getSize(materialFinder).height, 44);
  },
      variant: const TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.macOS,
      }));

  // D:3: app bar titles are 15 / 500 / ink.
  testWidgets('D:3 the score pager title is 15 / 500 / ink', (tester) async {
    // ScorePagerScreen calls SystemChrome on dispose.
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (_) async => null,
    );
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const ScorePagerScreen(
          items: [ScoreItem(id: 'a', title: '빈 곡', subtitle: '', mood: '')],
          initialIndex: 0,
        ),
      ),
    );

    _expectAppBarTitle(tester, '빈 곡');
    expect(
      tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor,
      const Color(0xFF000000),
    );
  });

  testWidgets('D:3 the join screen title is 15 / 500 / ink', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: JoinTeamScreen(
          teamApi: TeamApi(
            client: ApiClient(baseUrl: 'http://api.test/api'),
            tokenStorage: FakeTokenStorage(),
          ),
        ),
      ),
    );

    _expectAppBarTitle(tester, '코드로 팀 합류');
  });
}
