import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lb_gastro_admin/api.dart';
import 'package:lb_gastro_admin/main.dart';
class NoticeApi extends OwnerApi{
  bool read=false;
  @override Future<ReportReply> overview(String token,String? etag)async=>const ReportReply({'business':'Local A','serverDay':'2026-12-20','today':{},'week':{},'month':{},'projection':{}},null);
  @override Future<Map<String,dynamic>> notifications(String token,{int? before})async=>{
    'business':'Local A','unread':read?0:1,'items':[{'id':1,'kind':'low_stock','title':'Stock bajo','message':'Pancho: quedan 3 unidades.','createdAt':'2026-12-20T12:00:00Z','readAt':read?'2026-12-20T12:01:00Z':null}]
  };
  @override Future<void> readNotification(String token,int id)async{read=true;}
}
void main(){
 testWidgets('bandeja de avisos del negocio y lectura',(tester)async{
   tester.view.physicalSize=const Size(390,844);tester.view.devicePixelRatio=1;
   addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
   final api=NoticeApi();
   await tester.pumpWidget(MaterialApp(home:OwnerHome(api:api,token:'test',onExpired:(){},onLogout:(){})));
   await tester.pumpAndSettle();
   await tester.tap(find.text('Avisos'));await tester.pumpAndSettle();
   expect(find.text('Notificaciones'),findsOneWidget);
   expect(find.textContaining('Pancho: quedan 3 unidades.'),findsOneWidget);
   await tester.tap(find.text('Stock bajo'));await tester.pumpAndSettle();
   expect(api.read,isTrue);
   await tester.pumpWidget(const SizedBox.shrink());
 });
}
