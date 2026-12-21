import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lb_gastro_admin/main.dart';
import 'package:lb_gastro_admin/api.dart';

class FakeApi extends OwnerApi {
  @override Future<Map<String,dynamic>> notifications(String token,{int? before}) async => {'business':'Un Panchito','items':[],'unread':0};
  String? period,anchor;
  @override
  Future<ReportReply> overview(String token,String? etag) async =>
    const ReportReply({'business':'Panchito','serverDay':'2026-12-17','today':{},'week':{},'month':{'from':'2026-12-01'},'projection':{}},'general');
  @override
  Future<ReportReply> report(String token,String period,String? etag,{String? anchor})async{
    this.period=period;this.anchor=anchor;
    return const ReportReply({'business':'Panchito','serverDay':'2026-12-17','orderCount':0,'revenueCents':0},'report');
  }
}
void main(){
  testWidgets('navegación de períodos, retorno a hoy y bloqueo de futuro',(tester) async {
    tester.view.physicalSize=const Size(390,844);tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
    final api=FakeApi();
    await tester.pumpWidget(MaterialApp(home:OwnerHome(api:api,token:'test',onExpired:(){},onLogout:(){})));
    await tester.pumpAndSettle();
    expect(find.text('Resumen general'),findsOneWidget);
    await tester.tap(find.text('Ventas'));await tester.pumpAndSettle();
    expect(find.text('17 de diciembre'),findsOneWidget);
    expect(tester.widget<IconButton>(find.byWidgetPredicate((w)=>w is IconButton&&w.tooltip=='Período siguiente')).onPressed,isNull);
    await tester.tap(find.byTooltip('Período anterior'));await tester.pumpAndSettle();
    expect(api.anchor,'2026-12-16');
    expect(find.text('16 de diciembre'),findsOneWidget);
    await tester.tap(find.byTooltip('Período siguiente'));await tester.pumpAndSettle();
    expect(api.anchor,isNull);
    await tester.tap(find.text('Semana'));await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Período anterior'));await tester.pumpAndSettle();
    expect(api.period,'week');expect(api.anchor,'2026-12-07');
    await tester.tap(find.text('Mes'));await tester.pumpAndSettle();
    expect(api.period,'month');expect(api.anchor,isNull);
    await tester.tap(find.byTooltip('Período anterior'));await tester.pumpAndSettle();
    expect(api.anchor,'2026-11-01');expect(find.text('Noviembre 2026'),findsOneWidget);
    await tester.tap(find.text('Volver al período actual'));await tester.pumpAndSettle();
    expect(api.anchor,isNull);expect(find.text('Diciembre 2026'),findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
