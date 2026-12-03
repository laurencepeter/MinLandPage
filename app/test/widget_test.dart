import 'package:flutter_test/flutter_test.dart';
import 'package:rdlg_apps/src/models.dart';

void main() {
  test('iconPath maps built-in and uploaded icons', () {
    expect(iconPath('nginx.svg'), '/hub-static/icons/nginx.svg');
    expect(iconPath('upload:12'), '/icons/12');
    expect(iconPath('../../etc/passwd'), isNull);
    expect(iconPath(null), isNull);
  });

  test('Me initials and first name', () {
    final me = Me(name: 'Alice Tester', email: '', groups: const [], isAdmin: false);
    expect(me.initials, 'AT');
    expect(me.firstName, 'Alice');
  });

  test('locked links parse without URL', () {
    final l = HubLink.fromJson({'id': 1, 'name': 'Grafana', 'categoryId': 2, 'locked': true});
    expect(l.locked, isTrue);
    expect(l.url, isEmpty);
  });
}
