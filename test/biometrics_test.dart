import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lb_gastro_admin/api.dart';
import 'package:lb_gastro_admin/biometrics.dart';
import 'package:lb_gastro_admin/main.dart';

class FakeBiometric extends BiometricLogin {
  RememberedSession? session;
  bool approved=true;
  int prompts=0;
  @override Future<bool> available()async=>true;
  @override Future<bool> enrolled()async=>session!=null;
  @override Future<bool> authenticate()async{prompts++;return approved;}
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
    return const ReportReply({'business':'Un Panchito','serverDay':'2026-12-21','today':{},'week':{},'month':{'from':'2026-12-01'},'projection':{}},null);
  }
  @override Future<Map<String,dynamic>> notifications(String token,{int? before})async=>{'business':'Un Panchito','items':[],'unread':0};
  @override Future<void> logout(String token)async{}
}
void main(){
  void size(WidgetTester tester){
    tester.view.physicalSize=const Size(420,1000);tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  }

  testWidgets('guarda un token, pide biometría automáticamente una vez y valida revocación', (tester)async{
    size(tester);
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
    await tester.pumpWidget(const SizedBox());
    unlocked=null;bio.approved=false;
    final before=bio.prompts;
    await tester.pumpWidget(login());await tester.pumpAndSettle();
    expect(bio.prompts,before+1);expect(unlocked,isNull);expect(api.checks,0);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(bio.prompts,before+1);
    bio.approved=true;
    await tester.tap(find.text('Ingresar con biometría'));await tester.pumpAndSettle();
    expect(unlocked,'new-session');expect(api.checks,1);
    unlocked=null;api.revoked=true;
    await tester.tap(find.text('Ingresar con biometría'));await tester.pumpAndSettle();
    expect(unlocked,isNull);expect(bio.session,isNull);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('el fondo no cierra sesión y una nueva instancia requiere biometría', (tester)async{
    size(tester);
    final api=LoginApi(),bio=FakeBiometric()..session=RememberedSession('prueba','token-guardado',DateTime.now().add(const Duration(days:1)));
    Widget gate()=>MaterialApp(home:AccountGate(api:api,biometrics:bio));
    await tester.pumpWidget(gate());await tester.pumpAndSettle();
    expect(find.byType(OwnerHome),findsOneWidget);
    expect(bio.prompts,1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.byType(OwnerHome),findsOneWidget);expect(bio.prompts,1);
    await tester.pumpWidget(const SizedBox());
    bio.approved=false;
    await tester.pumpWidget(gate());await tester.pumpAndSettle();
    expect(bio.prompts,2);
    expect(find.byType(LoginScreen),findsOneWidget);
    expect(find.byType(OwnerHome),findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
