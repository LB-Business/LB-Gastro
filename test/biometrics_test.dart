import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lb_gastro_admin/api.dart';
import 'package:lb_gastro_admin/biometrics.dart';
import 'package:lb_gastro_admin/main.dart';

class FakeBiometric extends BiometricLogin {
  RememberedSession? session;
  bool approved=true;
  @override Future<bool> available()async=>true;
  @override Future<bool> enrolled()async=>session!=null;
  @override Future<bool> authenticate()async=>approved;
  @override Future<RememberedSession?> read()async=>session;
  @override Future<void> save(RememberedSession value)async{session=value;}
  @override Future<void> clear()async{session=null;}
}
class LoginApi extends OwnerApi {
  bool revoked=false,requestedRemember=false;
  int checks=0;
  @override Future<Map<String,dynamic>> loginDetails(String username,String password,{bool rememberBiometric=false})async{
    requestedRemember=rememberBiometric;
    return {'accessToken':'new-session','expiresAt':DateTime.now().add(const Duration(days:30)).toIso8601String(),'mustChangePassword':false};
  }
  @override Future<ReportReply> overview(String token,String? etag)async{
    checks++;
    if(revoked)throw const ApiFailure(401,'Sesión vencida');
    return const ReportReply({},null);
  }
  @override Future<void> logout(String token)async{}
}
void main(){
  testWidgets('biometría conserva sesión, exige verificación y chequea revocación remota',(tester)async{
    tester.view.physicalSize=const Size(420,1000);tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
    final bio=FakeBiometric(),api=LoginApi();
    String? unlocked;bool? remembered;
    Widget login()=>MaterialApp(home:LoginScreen(api:api,biometrics:bio,onLogin:(token,enabled){unlocked=token;remembered=enabled;}));
    await tester.pumpWidget(login());await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0),'prueba');
    await tester.enterText(find.byType(TextField).at(1),'una-clave-test');
    await tester.tap(find.text('Activar huella o Face ID'));await tester.pumpAndSettle();
    await tester.tap(find.text('Ingresar'));await tester.pumpAndSettle();
    expect(api.requestedRemember,isTrue);expect(unlocked,'new-session');expect(remembered,isTrue);
    expect(bio.session!.token,'new-session');expect(bio.session!.encode(),isNot(contains('una-clave-test')));
    await tester.pumpWidget(const SizedBox());await tester.pumpWidget(login());await tester.pumpAndSettle();
    unlocked=null;bio.approved=false;
    await tester.tap(find.text('Ingresar con biometría'));await tester.pumpAndSettle();
    expect(unlocked,isNull);expect(api.checks,0);
    bio.approved=true;
    await tester.tap(find.text('Ingresar con biometría'));await tester.pumpAndSettle();
    expect(unlocked,'new-session');expect(api.checks,1);
    unlocked=null;api.revoked=true;
    await tester.tap(find.text('Ingresar con biometría'));await tester.pumpAndSettle();
    expect(unlocked,isNull);expect(bio.session,isNull);
  });
}
