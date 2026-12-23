import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lb_gastro_admin/api.dart';
import 'package:lb_gastro_admin/main.dart';

class InventoryApi extends OwnerApi {
  @override Future<ReportReply> overview(String token,String? etag)async=>const ReportReply({'business':'Un Panchito','serverDay':'2026-12-21','today':{},'week':{},'month':{'from':'2026-12-01'},'projection':{}},'general');
  @override Future<Map<String,dynamic>> notifications(String token,{int? before})async=>{'business':'Un Panchito','items':[],'unread':0};
  @override Future<ReportReply> stock(String token)async=>const ReportReply({'business':'Un Panchito','devices':[{'deviceId':'Caja 1','receivedAt':'2026-12-21T12:00:00Z','stale':true,'items':[
    {'name':'Panes','category':'Insumos','quantity':4,'threshold':5},
    {'name':'Salchicha veggie','category':'Insumos','quantity':null,'threshold':null},
    {'name':'Agua','category':'Bebidas','quantity':0,'threshold':null},
  ]}]},null);
}
void main(){
  testWidgets('stock separado de ventas con cantidades agotadas, sin cargar y desactualizadas',(tester)async{
    tester.view.physicalSize=const Size(390,844);tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home:OwnerHome(api:InventoryApi(),token:'test',onExpired:(){},onLogout:(){})));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Stock'));await tester.pumpAndSettle();
    expect(find.text('Stock disponible'),findsOneWidget);
    expect(find.text('Panes'),findsOneWidget);
    expect(find.text('4 u.'),findsOneWidget);
    expect(find.text('0 u.'),findsOneWidget);
    expect(find.text('Sin cargar'),findsOneWidget);
    expect(find.text('Puede estar desactualizado.'),findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
