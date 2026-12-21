import 'package:flutter_test/flutter_test.dart';
import 'package:hymn_app/models/team_summary.dart';

const _t1Json = <String, Object?>{
  'id': 't1',
  'name': '찬양팀',
  'church_id': 'c1',
  'church_name': '은혜교회',
  'role': 'member',
};

void main() {
  group('TeamSummary.fromJson', () {
    test('AC-1 reads the five snake_case fields', () {
      final team = TeamSummary.fromJson(Map<String, dynamic>.of(_t1Json));

      expect(team.id, 't1');
      expect(team.name, '찬양팀');
      expect(team.churchId, 'c1');
      expect(team.churchName, '은혜교회');
      expect(team.role, 'member');
    });

    test('AC-1 accepts an empty church_name', () {
      final team = TeamSummary.fromJson(
        Map<String, dynamic>.of(_t1Json)..['church_name'] = '',
      );

      expect(team.churchName, '');
    });

    final invalid = <String, Map<String, dynamic>>{
      'missing id': Map<String, dynamic>.of(_t1Json)..remove('id'),
      'empty id': Map<String, dynamic>.of(_t1Json)..['id'] = '',
      'non-string id': Map<String, dynamic>.of(_t1Json)..['id'] = 1,
      'missing name': Map<String, dynamic>.of(_t1Json)..remove('name'),
      'empty name': Map<String, dynamic>.of(_t1Json)..['name'] = '',
      'missing church_id': Map<String, dynamic>.of(_t1Json)
        ..remove('church_id'),
      'null church_name': Map<String, dynamic>.of(_t1Json)
        ..['church_name'] = null,
      'non-string role': Map<String, dynamic>.of(_t1Json)..['role'] = 3,
    };
    invalid.forEach((name, json) {
      test('AC-1 throws FormatException on $name', () {
        expect(() => TeamSummary.fromJson(json), throwsFormatException);
      });
    });
  });

  // AC-7: what is remembered must come back unchanged.
  test('AC-7 toJson round-trips through fromJson with the same keys', () {
    final team = TeamSummary.fromJson(Map<String, dynamic>.of(_t1Json));

    expect(team.toJson(), _t1Json);
    expect(
      TeamSummary.fromJson(Map<String, dynamic>.of(team.toJson())),
      team,
    );
  });

  test('AC-7 equality covers all five fields', () {
    const a = TeamSummary(
      id: 't1',
      name: '찬양팀',
      churchId: 'c1',
      churchName: '은혜교회',
      role: 'member',
    );
    const same = TeamSummary(
      id: 't1',
      name: '찬양팀',
      churchId: 'c1',
      churchName: '은혜교회',
      role: 'member',
    );
    const otherRole = TeamSummary(
      id: 't1',
      name: '찬양팀',
      churchId: 'c1',
      churchName: '은혜교회',
      role: 'leader',
    );
    const otherName = TeamSummary(
      id: 't1',
      name: '청년부',
      churchId: 'c1',
      churchName: '은혜교회',
      role: 'member',
    );

    expect(a, same);
    expect(a.hashCode, same.hashCode);
    expect(a == otherRole, isFalse);
    expect(a == otherName, isFalse);
  });

  group('teamLabel (D:47 yes)', () {
    test('AC-3 joins church and team name with " · "', () {
      const team = TeamSummary(
        id: 't1',
        name: '찬양팀',
        churchId: 'c1',
        churchName: '은혜교회',
        role: 'member',
      );

      expect(teamLabel(team), '은혜교회 · 찬양팀');
    });

    test('AC-3 an empty church name shows the team name only', () {
      const team = TeamSummary(
        id: 't9',
        name: '청년부',
        churchId: 'c9',
        churchName: '',
        role: 'member',
      );

      expect(teamLabel(team), '청년부');
    });
  });
}
