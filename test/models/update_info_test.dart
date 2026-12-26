import 'package:flutter_test/flutter_test.dart';
import 'package:hymn_app/models/update_info.dart';

Map<String, dynamic> _valid() => {
      'version': '0.5.0',
      'build': 5,
      'apk_url': 'https://files.test/hymn.apk',
    };

void main() {
  test('FR-2 a full body is read and unknown fields are ignored', () {
    final info = UpdateInfo.tryParse({..._valid(), 'notes': 'x'});

    expect(info?.version, '0.5.0');
    expect(info?.build, 5);
    expect(info?.apkUrl, Uri.parse('https://files.test/hymn.apk'));
  });

  for (final field in ['version', 'build', 'apk_url']) {
    test('AC-4 a missing or null $field is rejected', () {
      expect(UpdateInfo.tryParse(_valid()..remove(field)), isNull);
      expect(UpdateInfo.tryParse({..._valid(), field: null}), isNull);
    });
  }

  final wrong = <String, Map<String, dynamic>>{
    'numeric version': {'version': 5},
    'string build': {'build': '5'},
    'fractional build': {'build': 5.5},
    'zero build': {'build': 0},
    'negative build': {'build': -5},
    'http url': {'apk_url': 'http://files.test/hymn.apk'},
    'relative url': {'apk_url': '/hymn.apk'},
    'url without host': {'apk_url': 'https:///hymn.apk'},
    'empty url': {'apk_url': ''},
    'numeric url': {'apk_url': 1},
  };
  wrong.forEach((name, change) {
    test('AC-4 FR-2 $name is rejected', () {
      expect(UpdateInfo.tryParse({..._valid(), ...change}), isNull);
    });
  });

  test('AC-4 a body that is not an object is rejected', () {
    expect(UpdateInfo.tryParse(null), isNull);
    expect(UpdateInfo.tryParse([_valid()]), isNull);
    expect(UpdateInfo.tryParse('0.5.0'), isNull);
  });
}
