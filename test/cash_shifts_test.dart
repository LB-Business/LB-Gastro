import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lb_gastro_admin/main.dart';
import 'package:lb_gastro_admin/api.dart';

class FakeCashApi extends OwnerApi {
  Map<String,dynamic> shift(String name,int? counted)=> {
    'name':name,'deviceId':'caja-1','responsible':'Prueba','windowStart':1797840000000,'windowEnd':1797868800000,
    'openedAt':1797840000000,'closedAt':counted==null?null:1797868800000,
    'cashCents':1000000,'cardCents':500000,'transferCents':300000,
    'openingCents':100000,'cashInCents':0,'cashOutCents':0,
    'paidCount':5,'voidedCount':0,'countedCents':counted,
    'closingNote':counted==null?'':'Prueba de cierre','receivedAt':'2026-12-21T15:00:00Z'
  };
  @override Future<Map<String,dynamic>> cashShifts(String token,String day)async=> {
    'business':'Un Panchito','serverDay':'2026-12-21','items':[
      shift('Mañana',1090000),shift('Tarde',1110000),shift('Noche',1100000),shift('Abierto',null)
    ]
  };
}
void main(){
  testWidgets('muestra faltante, sobrante y caja cuadrada solo con cierre',(tester)async{
    tester.view.physicalSize=const Size(480,3100);tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home:OwnerCashShifts(api:FakeCashApi(),token:'test',onExpired:(){})));
    await tester.pumpAndSettle();
    expect(find.text('Faltante de caja'),findsOneWidget);
    expect(find.text('Sobrante de caja'),findsOneWidget);
    expect(find.text('Caja cuadrada'),findsOneWidget);
    expect(find.text('El efectivo contado se registra al cerrar el turno.'),findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
