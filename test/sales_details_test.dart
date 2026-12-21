import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lb_gastro_admin/api.dart';
import 'package:lb_gastro_admin/main.dart';

Map<String, dynamic> shift(String day, {String name = 'Mañana', int hour = 8, int? counted}) {
  final t = DateTime.parse('${day}T03:00:00Z').add(Duration(hours: hour));
  return {
    'name': name, 'windowStart': t.millisecondsSinceEpoch,
    'windowEnd': t.add(const Duration(hours: 8)).millisecondsSinceEpoch,
    'closedAt': counted == null ? null : t.add(const Duration(hours: 8)).millisecondsSinceEpoch,
    'responsible': 'Cajero', 'deviceId': 'caja-1',
    'cashCents': 500000, 'cardCents': 300000, 'transferCents': 100000,
    'paidCount': 3, 'voidedCount': 1, 'openingCents': 100000,
    'cashInCents': 10000, 'cashOutCents': 20000, 'countedCents': counted,
  };
}
class ShiftApi extends OwnerApi {
  final requested = <String>[];
  bool fail = false;
  @override
  Future<Map<String, dynamic>> cashShifts(String token, String day) async {
    requested.add(day);
    if (fail && day == '2026-12-03') throw const ApiFailure(503, 'Sin conexión');
    return {'day': day, 'items': [shift(day, counted: 590000)]};
  }
}
void main() {
  test('agrupa horarios configurados, ventas y arqueos sin compensar faltantes y sobrantes', () {
    final groups = summarizeSalesShifts([
      shift('2026-12-01', counted: 580000),
      shift('2026-12-02', counted: 610000),
      shift('2026-12-03'),
      shift('2026-12-04', hour: 9, counted: 590000),
      shift('2026-12-04', name: 'Noche', hour: 0, counted: 590000),
    ]);
    expect(groups, hasLength(3));
    final morning = groups.singleWhere((g) => g['schedule'] == '08:00–16:00');
    expect(morning['cashCents'], 1500000);
    expect(morning['paidCount'], 9);
    expect(morning['closedCount'], 2);
    expect(morning['openCount'], 1);
    expect(morning['shortageCents'], 10000);
    expect(morning['surplusCents'], 20000);
  });
  testWidgets('consulta todos los días y no publica un resumen parcial cuando falla', (tester) async {
    tester.view.physicalSize = const Size(430, 1700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = ShiftApi();
    Widget view(String from, String to) => MaterialApp(home: Scaffold(body: SingleChildScrollView(
      child: SalesShiftBreakdown(api: api, token: 'test', from: from, to: to, onExpired: () {}),
    )));
    await tester.pumpWidget(view('2026-12-01', '2026-12-07'));
    await tester.pumpAndSettle();
    expect(api.requested, hasLength(7));
    expect(find.text('Mañana · 08:00–16:00'), findsOneWidget);
    expect(find.text('\$ 63.000'), findsNWidgets(2));
    api.requested.clear();
    await tester.pumpWidget(view('2026-11-01', '2026-11-30'));
    await tester.pumpAndSettle();
    expect(api.requested, hasLength(30));
    expect(api.requested.first, '2026-11-01');
    expect(api.requested.last, '2026-11-30');
    api.fail = true;
    await tester.pumpWidget(view('2026-12-01', '2026-12-07'));
    await tester.pumpAndSettle();
    expect(find.text('Sin conexión'), findsOneWidget);
    expect(find.text('Total de turnos sincronizados'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('ticket conserva renglones, salsas, importes y estado anulado', (tester) async {
    tester.view.physicalSize = const Size(400, 1150);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: OwnerSaleTicket(
      business: 'Un Panchito', order: {
        'number': 2, 'createdAt': '2026-12-21T12:38:00Z',
        'payment': 'Efectivo', 'status': 'voided', 'voidReason': 'Error',
        'totalCents': 1100000, 'lines': [
          {'name': 'Pancho con piel', 'quantity': 1, 'notes': 'Sabora, Mostaza', 'unitPriceCents': 400000, 'totalCents': 400000},
          {'name': 'Agua', 'quantity': 1, 'notes': '', 'unitPriceCents': 300000, 'totalCents': 300000},
          {'name': 'Pancho sin piel', 'quantity': 1, 'notes': 'Barbacoa', 'unitPriceCents': 400000, 'totalCents': 400000},
        ],
      },
    ))));
    expect(find.text('UN PANCHITO'), findsOneWidget);
    expect(find.text('PEDIDO 002'), findsOneWidget);
    expect(find.text('› Sabora, Mostaza'), findsOneWidget);
    expect(find.text('› Barbacoa'), findsOneWidget);
    expect(find.text('\$ 11.000'), findsOneWidget);
    expect(find.text('ANULADO'), findsOneWidget);
    expect(find.text('TOTAL ORIGINAL'), findsOneWidget);
  });
}
