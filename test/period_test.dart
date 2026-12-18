import 'package:flutter_test/flutter_test.dart';
import 'package:lb_gastro_admin/main.dart';

void main(){
  test('semanas lunes a domingo y fechas entre meses y años',(){
    final date=DateTime(2026,12,17);
    expect(dayKey(periodStart('week',date)),'2026-12-14');
    expect(dayKey(periodEnd('week',date)),'2026-12-20');
    expect(dayKey(shiftPeriod('week',date,-1)),'2026-12-07');
    expect(dayKey(shiftPeriod('week',date,1)),'2026-12-21');
    expect(dayKey(shiftPeriod('month',date,-1)),'2026-11-01');
    expect(dayKey(shiftPeriod('month',DateTime(2026,1,1),-1)),'2025-12-01');
    expect(dayKey(shiftPeriod('today',DateTime(2026,1,1),-1)),'2025-12-31');
    expect(dayKey(periodEnd('month',DateTime(2024,2,8))),'2024-02-29');
  });
}
