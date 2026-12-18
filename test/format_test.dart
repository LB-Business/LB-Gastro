import 'package:flutter_test/flutter_test.dart';
import 'package:lb_gastro_admin/main.dart';
void main(){
  test('formatos de Argentina',(){
    expect(money(400000),'\$ 4.000');
    expect(money(123456),'\$ 1.234,56');
    expect(dateLabel('2026-12-17'),'17/12/2026');
    expect(localTime('2026-12-17T12:30:00Z'),'17/12 · 09:30');
  });
}
