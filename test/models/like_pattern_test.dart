import 'package:cyrodracs_frontend/widgets/filters/like_pattern.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('typed % and _ are plain text', () {
    expect(likeContains('Nikon'), '%Nikon%');
    expect(likeContains('50%'), r'%50\%%');
    expect(likeContains('a_b'), r'%a\_b%');
    expect(likeContains(r'c:\x'), r'%c:\\x%');
  });
}
