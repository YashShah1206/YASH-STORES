import 'package:flutter_test/flutter_test.dart';
import 'package:yash_stores/domain.dart';

void main() {
  test('rupees convert exactly to integer paise', () {
    expect(paise('123.09'), 12309);
    expect(paise('7.5'), 750);
    expect(paise('0'), 0);
    expect(rupees(105), '1.05');
    expect(paise('21474836.47'), 2147483647);
    for (final bad in ['-1', '1.555', '1e3', '21474836.48', 'abc', '']) {
      expect(paise(bad), isNull);
    }
  });

  test('child categories use their actual parent name', () {
    final parent = Category({'id': 'a', 'name': 'Parent', 'version': 1});
    final child = Category({'id': 'b', 'name': 'Child', 'parentId': 'a', 'version': 3});
    expect(child.version, 3);
    expect(child.label([child, parent]), 'Parent / Child');
  });

  test('only owner and admin see product editing', () {
    for (final role in ['OWNER', 'ADMIN', 'BILLING', 'VIEWER']) {
      final member = Member({
        'id': 'a',
        'displayName': 'Name',
        'username': 'user',
        'role': role,
        'active': true,
        'version': 1,
      });
      expect(member.canEdit, ['OWNER', 'ADMIN'].contains(role));
    }
  });
}
