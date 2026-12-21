import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lb_gastro_admin/main.dart';
import 'package:lb_gastro_admin/api.dart';

class PagedApi extends OwnerApi {
  @override Future<Map<String,dynamic>> notifications(String token,{int? before}) async => {'business':'Un Panchito','items':[],'unread':0};
  final requests=<String?>[];
  @override Future<ReportReply> overview(String token,String? etag)async =>
    const ReportReply({'business':'Un Panchito','serverDay':'2026-12-17','today':{},'week':{},'month':{'from':'2026-12-01'},'projection':{}},'overview');
  Map<String,dynamic> row(int n)=>{'deviceId':'d','localId':n,'number':n,'createdAt':'2026-12-17T12:00:00Z','payment':'Efectivo','status':'paid','totalCents':400000,'lines':[]};
  @override Future<ReportReply> orders(String token,Map<String,String> filters,{String? cursor})async{
    requests.add(cursor);
    return ReportReply({'business':'Un Panchito','serverDay':'2026-12-17','orders':cursor==null?[row(3),row(2)]:[row(2),row(1)],'nextCursor':cursor==null?'next':null},null);
  }
}
void main(){
  testWidgets('pedidos acumulan páginas sin repetir registros',(tester)async{
    tester.view.physicalSize=const Size(390,844);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api=PagedApi();
    await tester.pumpWidget(MaterialApp(home:OwnerHome(api:api,token:'test',onExpired:(){},onLogout:(){})));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pedidos').last);await tester.pumpAndSettle();
    expect(find.text('2 pedidos cargados'),findsOneWidget);
    await tester.tap(find.text('Cargar 50 pedidos más'));await tester.pumpAndSettle();
    expect(api.requests,[null,'next']);
    expect(find.text('3 pedidos cargados · actualizá para ver los últimos'),findsOneWidget);
    expect(find.text('#002'),findsOneWidget);
    expect(find.text('Cargar 50 pedidos más'),findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
