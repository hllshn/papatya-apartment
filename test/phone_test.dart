import 'package:flutter_test/flutter_test.dart';
import 'package:papatya_apt/core/contact.dart';

String field(String raw) {
  final (c, d) = splitPhone(raw);
  return '${c.dial}|${formatLocal(c, d)}';
}

void main() {
  test('Türkiye: her girişten 10 hane, 3-3-2-2', () {
    expect(field('5534922220'), '90|553 492 22 20');
    expect(field('05534922220'), '90|553 492 22 20');
    expect(field('+90 553 492 22 20'), '90|553 492 22 20');
    expect(field('905534922220'), '90|553 492 22 20');
    expect(field('00905534922220'), '90|553 492 22 20');
    expect(field('553'), '90|553');
    expect(field('5534'), '90|553 4');
    expect(field('55349222201234'), '90|553 492 22 20');
    expect(field(''), '90|');
  });

  test('Almanya ve Hollanda', () {
    expect(field('+49 151 23456789'), '49|151 23456789');
    expect(field('0049 0151 2345678'), '49|151 2345678');
    expect(field('4915123456789'), '49|151 23456789');
    expect(field('+31 6 1234 5678'), '31|6 1234 5678');
    expect(field('0031612345678'), '31|6 1234 5678');
    expect(field('31612345678'), '31|6 1234 5678');
    // seçili ülkede yerel yazım
    final (c, d) = splitPhone('0612345678', fallback: phoneNL);
    expect((c, d), (phoneNL, '612345678'));
  });

  test('kayıt, gösterim ve WhatsApp uyumu', () {
    expect(storePhone(phoneTR, '553 492 22 20'), '05534922220');
    expect(storePhone(phoneDE, '151 23456789'), '+4915123456789');
    expect(storePhone(phoneNL, '6 1234 5678'), '+31612345678');
    expect(storePhone(phoneNL, ''), '');
    expect(normalizePhone('05534922220'), '905534922220');
    expect(normalizePhone('+4915123456789'), '4915123456789');
    expect(normalizePhone('+31612345678'), '31612345678');
    expect(displayPhone('05534922220'), '0553 492 22 20');
    expect(displayPhone('+4915123456789'), '+49 151 23456789');
    expect(displayPhone('+31612345678'), '+31 6 1234 5678');
  });
}
