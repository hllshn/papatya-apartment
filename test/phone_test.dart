import 'package:flutter_test/flutter_test.dart';
import 'package:papatya_apt/core/contact.dart';
import 'package:papatya_apt/features/shared/widgets.dart';

void main() {
  test('alan biçimi: her girişten 10 hane, 3-3-2-2', () {
    expect(phoneToField('5534922220'), '553 492 22 20');
    expect(phoneToField('05534922220'), '553 492 22 20');
    expect(phoneToField('+90 553 492 22 20'), '553 492 22 20');
    expect(phoneToField('905534922220'), '553 492 22 20');
    expect(phoneToField('00905534922220'), '553 492 22 20');
    expect(phoneToField('553'), '553');
    expect(phoneToField('5534'), '553 4');
    expect(phoneToField('55349222201234'), '553 492 22 20');
    expect(phoneToField(''), '');
  });
  test('kayıt biçimi ve WhatsApp uyumu', () {
    expect(phoneFromField('553 492 22 20'), '05534922220');
    expect(phoneFromField(''), '');
    expect(normalizeTrPhone(phoneFromField('553 492 22 20')), '905534922220');
  });
}
