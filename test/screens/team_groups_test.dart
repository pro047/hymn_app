import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hymn_app/data/api_client.dart';
import 'package:hymn_app/data/team_api.dart';
import 'package:hymn_app/data/token_storage.dart';
import 'package:hymn_app/models/team_summary.dart';
import 'package:hymn_app/screens/join_team_screen.dart';
import 'package:hymn_app/screens/team_pick_screen.dart';
import 'package:hymn_app/theme/app_theme.dart';
import 'package:hymn_app/widgets/team_selector.dart';

import '../support/fake_token_storage.dart';

TeamSummary _team(String id, String name, String churchId, String church) =>
    TeamSummary(
      id: id,
      name: name,
      churchId: churchId,
      churchName: church,
      role: 'member',
    );

// c2 comes first and c1 is interleaved; c3 shares c1's name; c4 has none.
final _teams = [
  _team('t1', '하늘팀', 'c2', '사랑교회'),
  _team('t2', '찬양팀', 'c1', '은혜교회'),
  _team('t3', '가온팀', 'c2', '사랑교회'),
  _team('t4', '청년부', 'c3', '은혜교회'),
  _team('t5', '새가족팀', 'c4', ''),
];

void _setView(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
}

Future<List<TeamSummary>> _pumpPick(
  WidgetTester tester, {
  List<TeamSummary>? teams,
}) async {
  final picked = <TeamSummary>[];
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: TeamPickScreen(
        teams: teams ?? _teams,
        onPicked: picked.add,
        onLogout: () async {},
      ),
    ),
  );
  await tester.pumpAndSettle();
  return picked;
}

TeamApi _teamApi(List<TeamSummary> teams) => TeamApi(
      client: ApiClient(
        baseUrl: 'http://api.test/api',
        httpClient: MockClient(
          (_) async => http.Response(
            jsonEncode([for (final t in teams) t.toJson()]),
            200,
            headers: {'content-type': 'application/json'},
          ),
        ),
      ),
      tokenStorage: FakeTokenStorage(
        initial: const AuthTokens(accessToken: 'a', refreshToken: 'r'),
      ),
    );

Future<void> _openSheet(WidgetTester tester, {List<TeamSummary>? teams}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: TeamSelector(
          current: _teams.first,
          teamApi: _teamApi(teams ?? _teams),
          onSelected: (_) {},
          onJoinRequested: () {},
          onUnauthorized: () {},
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(TeamSelector.buttonKey));
  await tester.pumpAndSettle();
}

/// The panel (nearest Material) around a row.
Finder _panelOf(Key row) =>
    find.ancestor(of: find.byKey(row), matching: find.byType(Material)).first;

Finder _inRow(Key row, Finder matching) =>
    find.descendant(of: find.byKey(row), matching: matching);

/// AC-5 to AC-8, shared by both lists.
void _expectGrouped(WidgetTester tester, Key Function(String) key) {
  Rect row(String id) => tester.getRect(find.byKey(key(id)));
  Rect panel(String id) => tester.getRect(_panelOf(key(id)));

  // AC-5: one title per church, team names only in the rows.
  expect(find.text('사랑교회'), findsOneWidget);
  for (final team in _teams) {
    expect(_inRow(key(team.id), find.byType(Text)), findsOneWidget);
    expect(_inRow(key(team.id), find.text(team.name)), findsOneWidget);
  }

  // AC-6: same name, different church id -> two titles and two panels.
  expect(find.text('은혜교회'), findsNWidgets(2));
  expect(panel('t1'), panel('t3'));
  final panels = {for (final t in _teams) panel(t.id)};
  expect(panels, hasLength(4));

  // AC-8: churches by first appearance, teams in response order.
  final graceTitles = find.text('은혜교회');
  final tops = [
    tester.getRect(find.text('사랑교회')).top,
    row('t1').top,
    row('t3').top,
    tester.getRect(graceTitles.at(0)).top,
    row('t2').top,
    tester.getRect(graceTitles.at(1)).top,
    row('t4').top,
    row('t5').top,
  ];
  for (var i = 1; i < tops.length; i++) {
    expect(tops[i], greaterThan(tops[i - 1]), reason: 'position $i');
  }

  // AC-7: no title, not even an empty one, for a church without a name.
  expect(find.text(''), findsNothing);
  expect(panel('t5').top - panel('t4').bottom, closeTo(20, 0.01));

  // FR-5
  final material = tester.widget<Material>(_panelOf(key('t1')));
  expect(material.color, AppColors.card);
  expect(
    material.shape,
    RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
      side: const BorderSide(color: AppColors.line),
    ),
  );
  final title = tester.widget<Text>(find.text('사랑교회')).style!;
  expect(title.fontSize, 13);
  expect(title.fontWeight, FontWeight.w500);
  expect(title.color, AppColors.muted);
  final name = tester.widget<Text>(find.text('가온팀')).style!;
  expect(name.fontSize, 15);
  expect(name.fontWeight, FontWeight.w400);
  expect(row('t3').height, 56);
  final dividers = find.descendant(
    of: _panelOf(key('t1')),
    matching: find.byType(Divider),
  );
  expect(dividers, findsOneWidget);
  final divider = tester.widget<Divider>(dividers);
  expect(divider.color, AppColors.line);
  expect(divider.thickness, 1);
  expect(row('t3').top - row('t1').bottom, closeTo(1, 0.01));
}

void main() {
  group('groupTeamsByChurch', () {
    test('AC-6 AC-8 groups by church id in order of first appearance', () {
      final ids = [
        for (final group in groupTeamsByChurch(_teams))
          [for (final team in group) team.id],
      ];
      expect(ids, [
        ['t1', 't3'],
        ['t2'],
        ['t4'],
        ['t5'],
      ]);
    });

    test('no teams gives no groups', () {
      expect(groupTeamsByChurch(const []), isEmpty);
    });
  });

  group('team pick screen', () {
    testWidgets('AC-5 AC-6 AC-7 AC-8 teams are grouped by church',
        (tester) async {
      _setView(tester, const Size(800, 1200));
      await _pumpPick(tester);

      _expectGrouped(tester, TeamPickScreen.optionKey);
    },
        variant: const TargetPlatformVariant({
          TargetPlatform.android,
          TargetPlatform.macOS,
        }));

    testWidgets('FR-6 every row keeps a muted chevron', (tester) async {
      _setView(tester, const Size(800, 1200));
      await _pumpPick(tester);

      final chevrons = find.byIcon(Icons.chevron_right_rounded);
      expect(chevrons, findsNWidgets(_teams.length));
      for (final icon in tester.widgetList<Icon>(chevrons)) {
        expect(icon.color, AppColors.muted);
      }
    });

    testWidgets('FR-4 at 800 the content is 560 wide, centered, 48 from top',
        (tester) async {
      _setView(tester, const Size(800, 1200));
      await _pumpPick(tester);

      final panel = tester.getRect(_panelOf(TeamPickScreen.optionKey('t1')));
      expect(panel.left, 120);
      expect(panel.right, 680);
      expect(tester.getRect(find.text('팀을 골라 주세요')).top, 48);
    });

    testWidgets('FR-4 at 360 the content keeps 20 on both sides',
        (tester) async {
      _setView(tester, const Size(360, 640));
      await _pumpPick(tester);

      final panel = tester.getRect(_panelOf(TeamPickScreen.optionKey('t1')));
      expect(panel.left, 20);
      expect(panel.right, 340);
      expect(tester.takeException(), isNull);
    });

    testWidgets('AC-9 the last of many teams can be scrolled to and picked',
        (tester) async {
      _setView(tester, const Size(360, 640));
      final many = [
        for (var i = 0; i < 30; i++) _team('m$i', '팀 $i', 'c1', '은혜교회'),
      ];
      final picked = await _pumpPick(tester, teams: many);
      final last = find.byKey(TeamPickScreen.optionKey('m29'));
      expect(tester.getRect(last).top, greaterThan(640));

      await tester.drag(
          find.byType(SingleChildScrollView), const Offset(0, -5000));
      await tester.pumpAndSettle();
      expect(tester.getRect(last).bottom, lessThanOrEqualTo(640));
      await tester.tap(last);

      expect(picked.map((t) => t.id), ['m29']);
    });
  });

  group('team selector sheet', () {
    testWidgets('AC-10 D:3 the sheet groups teams in the same panels',
        (tester) async {
      _setView(tester, const Size(800, 1200));
      await _openSheet(tester);

      _expectGrouped(tester, TeamSelector.optionKey);
    });

    testWidgets('AC-11 only the current team is tinted, 500 and checked',
        (tester) async {
      _setView(tester, const Size(800, 1200));
      await _openSheet(tester);

      Color? tint(String id) {
        final ink = tester.widget<Ink>(
            _inRow(TeamSelector.optionKey(id), find.byType(Ink)));
        return (ink.decoration! as ShapeDecoration).color;
      }

      expect(tint('t1'), AppColors.selected);
      expect(tint('t2'), isNot(AppColors.selected));
      expect(
        tester
            .widget<Text>(
                _inRow(TeamSelector.optionKey('t1'), find.text('하늘팀')))
            .style
            ?.fontWeight,
        FontWeight.w500,
      );
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      final check = _inRow(
          TeamSelector.optionKey('t1'), find.byIcon(Icons.check_rounded));
      expect(tester.widget<Icon>(check).color, AppColors.accentInk);
    });

    testWidgets('AC-12 a line separates the last group from 코드로 팀 합류',
        (tester) async {
      _setView(tester, const Size(800, 1200));
      await _openSheet(tester);

      final lastPanel =
          tester.getRect(_panelOf(TeamSelector.optionKey('t5')));
      final join = tester.getRect(find.byKey(TeamSelector.joinOptionKey));
      final between = find.byType(Divider).evaluate().where((element) {
        // Const dividers share one widget instance, so measure the element.
        final box = element.renderObject! as RenderBox;
        final rect = box.localToGlobal(Offset.zero) & box.size;
        return rect.top >= lastPanel.bottom && rect.bottom <= join.top;
      }).toList();
      expect(between, hasLength(1));
      expect((between.single.widget as Divider).color, AppColors.line);
    });

    testWidgets('AC-12 with no teams only the join entry is shown',
        (tester) async {
      await _openSheet(tester, teams: const []);

      expect(find.byKey(TeamSelector.joinOptionKey), findsOneWidget);
      expect(find.byType(Divider), findsNothing);
    });

    testWidgets('FR-7 the sheet is card with an 8 radius on top',
        (tester) async {
      await _openSheet(tester);

      final material = tester.widget<Material>(
        find
            .descendant(
              of: find.byType(BottomSheet),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(material.color, AppColors.card);
      expect(
        material.shape,
        const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
        ),
      );
    });
  });

  testWidgets('FR-3 the 초대 코드 field has the login field shape',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: JoinTeamScreen(teamApi: _teamApi(const [])),
      ),
    );

    final field = find.byKey(JoinTeamForm.codeFieldKey);
    expect(tester.getSize(field).height, closeTo(44, 0.01));
    expect(
      tester.getRect(find.text('초대 코드')).bottom,
      lessThanOrEqualTo(tester.getRect(field).top),
    );
    final decoration = tester.widget<TextField>(field).decoration!;
    expect(decoration.fillColor, AppColors.card);
    expect(decoration.enabledBorder!.borderSide.color, AppColors.lineStrong);
    expect(decoration.focusedBorder!.borderSide.color, AppColors.accent);
  });
}
