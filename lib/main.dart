import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'api.dart';
import 'biometrics.dart';
import 'push.dart';
import 'package:share_plus/share_plus.dart';

part 'sales_details.dart';
part 'inventory_details.dart';

const navy=Color(0xff0d2437),navyLight=Color(0xff18374b),mint=Color(0xff00b985),teal=Color(0xff007f60),paper=Color(0xfff3f7f7),ink=Color(0xff172c3a),muted=Color(0xff607785),line=Color(0xffdfe9eb),red=Color(0xffb54045);
const months=['enero','febrero','marzo','abril','mayo','junio','julio','agosto','septiembre','octubre','noviembre','diciembre'];
const shortMonths=['ene','feb','mar','abr','may','jun','jul','ago','sep','oct','nov','dic'];
const weekdays=['lunes','martes','miércoles','jueves','viernes','sábado','domingo'];
String money(num cents){
  final whole=(cents.abs()~/100).toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'),(_)=>'.');
  final rem=cents.abs().toInt()%100;
  return '${cents<0?'-':''}\$ $whole${rem==0?'':',${rem.toString().padLeft(2,'0')}'}';
}
String dateLabel(String raw){final p=raw.split('-');return p.length==3?'${p[2]}/${p[1]}/${p[0]}':raw;}
String dayKey(DateTime d)=>'${d.year.toString().padLeft(4,'0')}-${d.month.toString().padLeft(2,'0')}-${d.day.toString().padLeft(2,'0')}';
DateTime dateOnly(DateTime d)=>DateTime(d.year,d.month,d.day);
DateTime argentinaToday(){final a=DateTime.now().toUtc().subtract(const Duration(hours:3));return dateOnly(a);}
String localTime(String? raw){
  final d=DateTime.tryParse(raw??'')?.toUtc().subtract(const Duration(hours:3));
  if(d==null)return 'Aún no registrado';
  String pad(int v)=>v.toString().padLeft(2,'0');
  return '${pad(d.day)}/${pad(d.month)} · ${pad(d.hour)}:${pad(d.minute)}';
}
String shortDate(String raw){final d=DateTime.tryParse(raw);return d==null?raw:'${d.day} ${shortMonths[d.month-1]}';}
String capitalize(String text)=>text.isEmpty?text:text[0].toUpperCase()+text.substring(1);
List<Map<String,dynamic>> rows(Object? value)=>(value as List? ?? []).cast<Map<String,dynamic>>();
Map<String,dynamic> object(Object? value)=>value is Map<String,dynamic>?value:<String,dynamic>{};
num value(Map<String,dynamic> d,String key)=>d[key] is num?d[key] as num:0;
DateTime periodStart(String period,DateTime date){
  final d=dateOnly(date);
  if(period=='week')return DateTime(d.year,d.month,d.day-(d.weekday-1));
  if(period=='month')return DateTime(d.year,d.month,1);
  return d;
}
DateTime periodEnd(String period,DateTime date){
  final start=periodStart(period,date);
  if(period=='week')return DateTime(start.year,start.month,start.day+6);
  if(period=='month')return DateTime(start.year,start.month+1,0);
  return start;
}
DateTime shiftPeriod(String period,DateTime date,int offset){
  final start=periodStart(period,date);
  if(period=='week')return DateTime(start.year,start.month,start.day+7*offset);
  if(period=='month')return DateTime(start.year,start.month+offset,1);
  return DateTime(start.year,start.month,start.day+offset);
}
void main()=>runApp(const AdminApp());

class AdminApp extends StatelessWidget{
  const AdminApp({super.key});
  @override Widget build(BuildContext context)=>MaterialApp(
    debugShowCheckedModeBanner:false,title:'LB Gastro',
    locale:const Locale('es','AR'),supportedLocales:const [Locale('es','AR'),Locale('es')],
    localizationsDelegates:GlobalMaterialLocalizations.delegates,
    theme:ThemeData(useMaterial3:true,scaffoldBackgroundColor:paper,
      colorScheme:ColorScheme.fromSeed(seedColor:teal,surface:Colors.white),fontFamily:'Roboto',
      appBarTheme:const AppBarTheme(backgroundColor:navy,foregroundColor:Colors.white,scrolledUnderElevation:0,toolbarHeight:70),
      filledButtonTheme:FilledButtonThemeData(style:FilledButton.styleFrom(backgroundColor:teal,foregroundColor:Colors.white,padding:const EdgeInsets.symmetric(vertical:16,horizontal:20),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(14)))),
      inputDecorationTheme:InputDecorationTheme(filled:true,fillColor:Colors.white,border:OutlineInputBorder(borderRadius:BorderRadius.circular(14),borderSide:const BorderSide(color:line))),
      navigationBarTheme:const NavigationBarThemeData(indicatorColor:Color(0xffd6f4e9),backgroundColor:Colors.white),
    ),home:const AccountGate());
}
class AccountGate extends StatefulWidget{
  const AccountGate({super.key,this.api,this.biometrics});
  final OwnerApi? api;
  final BiometricLogin? biometrics;
  @override State<AccountGate> createState()=>_AccountGateState();
}
class _AccountGateState extends State<AccountGate>{
  late final OwnerApi api=widget.api??OwnerApi();
  late final BiometricLogin biometrics=widget.biometrics??BiometricLogin();
  String? token,message;
  bool ending=false;
  // The session remains only in memory while the process is alive.
  // Backgrounding or opening Control/Notification Center does not sign out.
  Future<void> clearRemembered()async{try{await biometrics.clear();}catch(_){}}
  Future<void> expire()async{
    if(ending)return;
    ending=true;
    if(mounted)Navigator.of(context).popUntil((route)=>route.isFirst);
    await clearRemembered();
    try{await OwnerPush.clearLocal().timeout(const Duration(seconds:5));}catch(_){}
    if(mounted)setState((){token=null;message='Tu sesión venció. Ingresá de nuevo.';ending=false;});
  }
  Future<void> signOut()async{
    if(ending)return;
    ending=true;
    final old=token;
    if(mounted)Navigator.of(context).popUntil((route)=>route.isFirst);
    await clearRemembered();
    try{await OwnerPush.clearLocal().timeout(const Duration(seconds:5));}catch(_){}
    if(mounted)setState((){token=null;message=null;ending=false;});
    if(old!=null){try{await api.logout(old);}catch(_){}}
  }
  @override Widget build(BuildContext context)=>token==null?
    LoginScreen(api:api,biometrics:biometrics,message:message,onLogin:(v,_)=>setState((){token=v;message=null;})):
    OwnerHome(key:ValueKey(token),api:api,token:token!,onExpired:expire,onLogout:signOut);
}
class BrandMark extends StatelessWidget{
  const BrandMark({super.key,this.size=45});
  final double size;
  @override Widget build(BuildContext context)=>ClipRRect(borderRadius:BorderRadius.circular(size*.24),child:Image.asset('assets/branding/lb-gastro.png',width:size,height:size,fit:BoxFit.cover,semanticLabel:'LB Gastro'));
}
Future<bool> passwordDialog(BuildContext context,OwnerApi api,String token,{String? temporaryCurrent}) async {
  final current=TextEditingController(text:temporaryCurrent??''),next=TextEditingController(),confirm=TextEditingController();
  bool busy=false;String? error;
  try {
    return await showDialog<bool>(context:context,barrierDismissible:false,builder:(ctx)=>StatefulBuilder(builder:(ctx,ss)=>AlertDialog(
      title:Text(temporaryCurrent!=null?'Creá una contraseña nueva':'Cambiar contraseña'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        Text(temporaryCurrent!=null?'Tu contraseña es temporal. Actualizala para continuar.':'Se cerrarán tus sesiones al confirmar.'),
        const SizedBox(height:12),
        if(temporaryCurrent==null)TextField(controller:current,obscureText:true,decoration:const InputDecoration(labelText:'Contraseña actual')),
        const SizedBox(height:10),TextField(controller:next,obscureText:true,decoration:const InputDecoration(labelText:'Nueva contraseña (mín. 12 caracteres)')),
        const SizedBox(height:10),TextField(controller:confirm,obscureText:true,decoration:const InputDecoration(labelText:'Confirmar contraseña')),
        if(error!=null)Padding(padding:const EdgeInsets.only(top:10),child:Text(error!,style:const TextStyle(color:red))),
      ])),
      actions:[TextButton(onPressed:busy?null:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),
        FilledButton(onPressed:busy?null:()async{
          if(next.text.length<12||next.text!=confirm.text){ss(()=>error='Usá al menos 12 caracteres y confirmá la misma contraseña.');return;}
          ss((){busy=true;error=null;});
          try{await api.changePassword(token,current.text,next.text);if(ctx.mounted)Navigator.pop(ctx,true);}
          catch(e){if(ctx.mounted)ss((){busy=false;error=e.toString();});}
        },child:Text(busy?'Guardando…':'Cambiar'))],
    )))??false;
  }finally{current.dispose();next.dispose();confirm.dispose();}
}
class LoginScreen extends StatefulWidget{
  const LoginScreen({super.key,required this.api,required this.biometrics,required this.onLogin,this.message});
  final OwnerApi api;final BiometricLogin biometrics;final void Function(String,bool) onLogin;final String? message;
  @override State<LoginScreen> createState()=>_LoginScreenState();
}
class _LoginScreenState extends State<LoginScreen> with WidgetsBindingObserver{
  final user=TextEditingController(),password=TextEditingController();
  bool busy=false,hide=true,canUseBiometrics=false,remembered=false,enableBiometrics=false;
  String? error;
  bool autoAttempted=false;
  @override void initState(){
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(checkBiometrics());
  }
  @override void didChangeAppLifecycleState(AppLifecycleState state){
    if(state==AppLifecycleState.resumed)maybeAutoBiometric();
  }
  Future<void> checkBiometrics()async{
    final available=await widget.biometrics.available(),saved=await widget.biometrics.enrolled();
    if(!mounted)return;
    setState((){canUseBiometrics=available;remembered=saved;enableBiometrics=saved&&available;});
    maybeAutoBiometric();
  }
  void maybeAutoBiometric(){
    if(!mounted||autoAttempted||busy||!canUseBiometrics||!remembered)return;
    final state=WidgetsBinding.instance.lifecycleState;
    if(state!=null&&state!=AppLifecycleState.resumed)return;
    // Attempt once per new login screen. A cancellation stays on login,
    // never loops when the biometric dialog itself changes app lifecycle.
    autoAttempted=true;
    if(user.text.isNotEmpty||password.text.isNotEmpty)return;
    unawaited(biometricSignIn());
  }
  Future<void> clearSaved()async{
    // Called after a verified password login, to replace or revoke only this phone's saved session.
    try{
      final old=await widget.biometrics.read();
      await widget.biometrics.clear();
      if(old!=null){try{await widget.api.logout(old.token);}catch(_){}}
    }catch(_){}
  }
  Future<void> biometricSignIn()async{
    autoAttempted=true;
    if(busy)return;
    setState((){busy=true;error=null;});
    try{
      if(!await widget.biometrics.authenticate()){
        if(mounted)setState(()=>error='No se completó la verificación. Podés ingresar con tu contraseña.');
        return;
      }
      final saved=await widget.biometrics.read();
      if(saved==null||saved.expired){
        await widget.biometrics.clear();
        if(mounted)setState((){remembered=false;error='Ingresá con tu contraseña para renovar la sesión.';});
        return;
      }
      // Always check the server: a remote reset or revoked account must not unlock.
      await widget.api.overview(saved.token,null);
      if(mounted)widget.onLogin(saved.token,true);
    }on ApiFailure catch(e){
      if(e.status==401||e.status==403){
        try{await widget.biometrics.clear();}catch(_){}
        if(mounted)setState((){remembered=false;error='La sesión ya no es válida. Ingresá con tu contraseña.';});
      }else if(mounted){setState(()=>error=e.message);}
    }catch(_){if(mounted)setState(()=>error='No se pudo usar la biometría. Ingresá con tu contraseña.');}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override void dispose(){WidgetsBinding.instance.removeObserver(this);user.dispose();password.dispose();super.dispose();}
  Future<void> login()async{
    autoAttempted=true;
    if(busy)return;
    if(user.text.trim().isEmpty||password.text.isEmpty){setState(()=>error='Completá tu usuario y contraseña.');return;}
    setState((){busy=true;error=null;});
    try{
      final useBiometric=enableBiometrics&&canUseBiometrics&&await widget.biometrics.authenticate();
      final reply=await widget.api.loginDetails(user.text.trim(),password.text,rememberBiometric:useBiometric);
      final token=reply['accessToken'] as String;
      if(!mounted){try{await widget.api.logout(token);}catch(_){}return;}
      if(reply['mustChangePassword']==true){
        final updated=await passwordDialog(context,widget.api,token,temporaryCurrent:password.text);
        try{await widget.api.logout(token);}catch(_){}
        if(mounted){password.clear();setState(()=>error=updated?'Contraseña actualizada. Ingresá con la nueva clave.':'Debés cambiar tu contraseña temporal.');}
      }else{
        await clearSaved();
        bool saved=false;
        if(useBiometric){
          try{
            final expires=DateTime.parse(reply['expiresAt'] as String);
            await widget.biometrics.save(RememberedSession(user.text.trim(),token,expires));
            saved=true;
          }catch(_){
            // Do not keep a long-lived unprotected login when keychain enrollment fails.
            try{await widget.api.logout(token);}catch(_){}
            if(mounted)setState(()=>error='No se pudo activar la biometría. Desmarcala e ingresá con tu contraseña.');
            return;
          }
        }
        if(mounted)widget.onLogin(token,saved);
      }
    }
    catch(e){if(mounted)setState(()=>error=e.toString());}
    finally{if(mounted)setState(()=>busy=false);}
  }
  @override Widget build(BuildContext context)=>Scaffold(
    body:SafeArea(child:Center(child:SingleChildScrollView(
      padding:const EdgeInsets.all(24),child:ConstrainedBox(constraints:const BoxConstraints(maxWidth:440),
      child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Container(padding:const EdgeInsets.all(24),decoration:BoxDecoration(color:navy,borderRadius:BorderRadius.circular(28)),child:const Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          BrandMark(size:82),SizedBox(height:14),Text('LB Gastro',style:TextStyle(color:Colors.white,fontSize:36,fontWeight:FontWeight.w900,letterSpacing:-1.4)),
          Text('Tu negocio, desde donde estés.',style:TextStyle(color:Color(0xffc2d2db),fontSize:16)),
        ])),
        const SizedBox(height:28),const Text('Ingresá a tu cuenta',style:TextStyle(fontSize:23,fontWeight:FontWeight.w800,color:ink)),const SizedBox(height:16),
        TextField(controller:user,enabled:!busy,autocorrect:false,enableSuggestions:false,textInputAction:TextInputAction.next,decoration:const InputDecoration(labelText:'Usuario',prefixIcon:Icon(Icons.person_outline))),
        const SizedBox(height:13),
        TextField(controller:password,enabled:!busy,obscureText:hide,onSubmitted:(_)=>login(),decoration:InputDecoration(labelText:'Contraseña',prefixIcon:const Icon(Icons.lock_outline),suffixIcon:IconButton(tooltip:hide?'Mostrar contraseña':'Ocultar contraseña',onPressed:()=>setState(()=>hide=!hide),icon:Icon(hide?Icons.visibility_outlined:Icons.visibility_off_outlined)))),
        if(canUseBiometrics)CheckboxListTile(
          contentPadding:EdgeInsets.zero,title:const Text('Activar huella o Face ID'),
          subtitle:const Text('Solo en este teléfono'),value:enableBiometrics,onChanged:busy?null:(v)=>setState(()=>enableBiometrics=v??false)),
        if(error!=null||widget.message!=null)...[const SizedBox(height:12),Text(error??widget.message!,style:const TextStyle(color:red))],
        const SizedBox(height:20),
        FilledButton(onPressed:busy?null:login,child:busy?const SizedBox.square(dimension:22,child:CircularProgressIndicator(strokeWidth:2,color:Colors.white)):const Text('Ingresar',style:TextStyle(fontWeight:FontWeight.w700,fontSize:16))),
        if(canUseBiometrics&&remembered)...[
          const SizedBox(height:12),
          OutlinedButton.icon(onPressed:busy?null:biometricSignIn,icon:const Icon(Icons.fingerprint,size:25),label:const Text('Ingresar con biometría')),
        ],
        const SizedBox(height:24),const Center(child:Text('LB CodeWorks',style:TextStyle(color:muted))),
      ]))))));
}

class OwnerHome extends StatefulWidget{
  const OwnerHome({super.key,required this.api,required this.token,required this.onExpired,required this.onLogout});
  final OwnerApi api;final String token;final VoidCallback onExpired,onLogout;
  @override State<OwnerHome> createState()=>_OwnerHomeState();
}
class _OwnerHomeState extends State<OwnerHome> with WidgetsBindingObserver{
  String period='today';
  DateTime? anchor; // null follows the current business day, including midnight
  DateTime? serverDay,checkedAt;
  int tab=0,epoch=0;
  Map<String,dynamic>? data;String? etag,error,businessName;
  bool loading=false,foreground=true,moreLoading=false,paged=false;
  String orderPeriod='all',orderPayment='',orderStatus='',orderNumber='';
  DateTime? orderAnchor,orderFrom,orderTo;
  String? nextCursor,pageError;
  bool get orderTab=>tab==2;
  Map<String,String> get orderFilters=>{'period':orderPeriod,
    if(['today','week','month'].contains(orderPeriod)&&orderAnchor!=null)'anchor':dayKey(orderAnchor!),
    if(orderPeriod=='custom')'from':dayKey(orderFrom??today),
    if(orderPeriod=='custom')'to':dayKey(orderTo??today),
    if(orderPayment.isNotEmpty)'payment':orderPayment,
    if(orderStatus.isNotEmpty)'status':orderStatus,
    if(orderNumber.isNotEmpty)'number':orderNumber,
  };
  Timer? timer;
  late final OwnerPush push=OwnerPush(widget.api,widget.token,onEvent:(opened){if(!mounted)return;if(opened)changeTab(3);unawaited(loadNotifications());});
  List<Map<String,dynamic>> notices=[];
  int unread=0;
  int? noticeBefore;
  String? noticeError,noticeBusiness;
  bool noticesLoading=false,noticesPaged=false,noticesLoaded=false,pushLoading=false,pushRegistered=false,exporting=false;
  DateTime get today=>serverDay??argentinaToday();
  DateTime get selected=>anchor??today;
  bool get general=>tab==0;
  @override void initState(){super.initState();WidgetsBinding.instance.addObserver(this);startPolling();load();unawaited(loadNotifications());unawaited(startPush());}
  @override void dispose(){push.dispose();timer?.cancel();WidgetsBinding.instance.removeObserver(this);super.dispose();}
  void startPolling(){timer?.cancel();timer=Timer.periodic(const Duration(seconds:15),(_){if(!foreground)return;if(tab!=3&&!loading)load();unawaited(loadNotifications(preserve:noticesPaged));});}
  @override void didChangeAppLifecycleState(AppLifecycleState state){
    foreground=state==AppLifecycleState.resumed;
    if(foreground){startPolling();load();if(tab!=3)unawaited(loadNotifications());if(!pushRegistered)unawaited(startPush());}else{timer?.cancel();}
  }
  void resetView(){epoch++;data=null;etag=null;error=null;checkedAt=null;loading=false;nextCursor=null;paged=false;moreLoading=false;pageError=null;}
  Future<void> load({bool force=false})async{
    if(tab==3){await loadNotifications();return;}
    if(!mounted||!foreground||loading||moreLoading)return;
    if(orderTab&&paged&&!force)return;
    final e=epoch,requestedPeriod=period,requestedAnchor=anchor==null?null:dayKey(anchor!),requestedGeneral=general,requestedOrders=orderTab,requestedStock=tab==4;
    final filters=orderFilters;
    setState(()=>loading=true);
    try{
      final reply=requestedStock?await widget.api.stock(widget.token):requestedOrders?await widget.api.orders(widget.token,filters):requestedGeneral?await widget.api.overview(widget.token,force?null:etag):
        await widget.api.report(widget.token,requestedPeriod,force?null:etag,anchor:requestedAnchor);
      if(!mounted||epoch!=e)return;
      setState((){
        if(reply.data!=null){
          data=reply.data;
          if(requestedOrders){nextCursor=data!['nextCursor'] as String?;paged=false;pageError=null;}
          businessName=data!['business']?.toString();
          final parsed=DateTime.tryParse(data!['serverDay']?.toString()??'');
          if(parsed!=null)serverDay=dateOnly(parsed);
        }
        etag=reply.etag;checkedAt=DateTime.now();error=null;
      });
    }on ApiFailure catch(ex){
      if(!mounted||epoch!=e)return;
      if(ex.status==401){widget.onExpired();return;}
      setState(()=>error=ex.status==404?'Actualizá el servidor de LB Gastro para habilitar esta consulta.':ex.message);
    }catch(_){if(mounted&&epoch==e)setState(()=>error='No pudimos actualizar la información.');}
    finally{if(mounted&&epoch==e)setState(()=>loading=false);}
  }
  void changeTab(int next){
    if(tab==next)return;
    setState((){tab=next;resetView();});
    load();
  }
  Future<void> startPush({bool ask=false})async{
    if(!mounted||!foreground||pushLoading||!OwnerPush.configured)return;
    setState(()=>pushLoading=true);
    bool ok=false;
    try{ok=await push.start(ask:ask);}
    catch(_){}
    finally{
      if(mounted){
        setState((){pushLoading=false;pushRegistered=ok;});
        if(ask&&!ok)ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content:Text(push.lastError??'No se pudieron habilitar los avisos.')));
      }
    }
  }
  Future<void> loadNotifications({bool append=false,bool preserve=false})async{
    if(!mounted||!foreground||noticesLoading||(append&&noticeBefore==null))return;
    setState(()=>noticesLoading=true);
    try{
      final d=await widget.api.notifications(widget.token,before:append?noticeBefore:null);
      if(!mounted)return;
      final incoming=rows(d['items']);
      setState((){
        unread=(d['unread'] as num?)?.toInt()??0;
        noticeBusiness=d['business']?.toString();
        businessName??=noticeBusiness;
        if(append){final ids=notices.map((n)=>n['id']).toSet();notices=[...notices,...incoming.where((n)=>ids.add(n['id']))];noticesPaged=true;}
        else if(preserve){final fresh={for(final n in incoming)n['id']:n};final oldIds=notices.map((n)=>n['id']).toSet();notices=[...incoming.where((n)=>!oldIds.contains(n['id'])),...notices.map((n)=>fresh[n['id']]??n)];}
        else{notices=incoming;noticesPaged=false;}
        if(!preserve||append)noticeBefore=(d['nextBefore'] as num?)?.toInt();
        noticesLoaded=true;noticeError=null;
      });
    }on ApiFailure catch(e){if(mounted){if(e.status==401){widget.onExpired();return;}setState(()=>noticeError=e.status==404?'Actualizá el backend a 0.8.0.':e.message);}}
    catch(_){if(mounted)setState(()=>noticeError='No se pudieron cargar las notificaciones.');}
    finally{if(mounted)setState(()=>noticesLoading=false);}
  }
  Future<void> markNotice(int id)async{
    try{await widget.api.readNotification(widget.token,id);if(mounted){setState((){notices=notices.map((n)=>n['id']==id?{...n,'readAt':DateTime.now().toUtc().toIso8601String()}:n).toList();});await loadNotifications(preserve:noticesPaged);}}
    on ApiFailure catch(e){if(e.status==401){widget.onExpired();return;}if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.message)));}
  }
  Future<void> markAllNotices()async{
    if(notices.isEmpty)return;
    try{await widget.api.readAllNotifications(widget.token,notices.first['id'] as int);await loadNotifications();}
    on ApiFailure catch(e){if(e.status==401){widget.onExpired();return;}if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.message)));}
  }
  Widget notificationsContent()=>RefreshIndicator(onRefresh:()=>loadNotifications(),child:ListView(
    padding:const EdgeInsets.fromLTRB(16,18,16,26),physics:const AlwaysScrollableScrollPhysics(),children:[
      Row(children:[Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[title('Notificaciones'),subtitle(noticeBusiness??businessName??'Mi negocio')])),if(unread>0)TextButton(onPressed:noticesLoading?null:markAllNotices,child:const Text('Marcar todas'))]),
      const SizedBox(height:10),
      if(OwnerPush.configured)panel(Row(children:[Expanded(child:Text(pushRegistered?'Avisos del teléfono activos':'Recibí alertas aunque no tengas abierta la app')),if(!pushRegistered)OutlinedButton(onPressed:pushLoading?null:()=>startPush(ask:true),child:Text(pushLoading?'Activando…':'Activar'))])),
      if(!OwnerPush.configured)subtitle('El historial se actualiza al consultar. Avisos push pendientes de configurar.'),
      if(OwnerPush.configured&&!pushRegistered&&!pushLoading&&push.lastError!=null)Padding(padding:const EdgeInsets.only(top:8),child:Text(push.lastError!,style:const TextStyle(color:red,fontSize:12))),
      const SizedBox(height:12),
      if(noticesLoading)const LinearProgressIndicator(minHeight:2),
      if(noticeError!=null)Text(noticeError!,style:const TextStyle(color:red)),
      if(notices.isEmpty&&noticesLoaded)panel(const Column(children:[Icon(Icons.notifications_none,size:38,color:muted),SizedBox(height:10),Text('No hay notificaciones'),Text('Los avisos de tu negocio aparecerán acá.',style:TextStyle(color:muted))])),
      for(final n in notices)Padding(padding:const EdgeInsets.only(bottom:8),child:panel(ListTile(
        contentPadding:EdgeInsets.zero,
        leading:CircleAvatar(backgroundColor:const Color(0xffffe9df),child:Icon(noticeIcon(n['kind']),color:red)),
        title:Text(n['title']?.toString()??'Aviso',style:TextStyle(fontWeight:n['readAt']==null?FontWeight.w900:FontWeight.w500)),
        subtitle:Text('${n['message']}\n${localTime(n['createdAt']?.toString())}'),
        trailing:n['readAt']==null?const Icon(Icons.circle,size:10,color:teal):null,
        onTap:n['readAt']==null?()=>markNotice(n['id'] as int):null,
      ))),
      if(noticeBefore!=null)OutlinedButton(onPressed:noticesLoading?null:()=>loadNotifications(append:true),child:const Text('Cargar más')),
    ]));
  Future<void> exportOwnerExcel()async{
    if(exporting)return;
    final d=today;
    final range=await showDateRangePicker(context:context,firstDate:DateTime(2000),lastDate:d,initialDateRange:DateTimeRange(start:DateTime(d.year,d.month),end:d),helpText:'Exportar ventas a Excel');
    if(range==null||!mounted)return;
    setState(()=>exporting=true);
    try{
      final from=dayKey(range.start),to=dayKey(range.end),bytes=await widget.api.exportExcel(widget.token,from,to);
      if(!mounted)return;
      final name='LB-Gastro-$from-$to.xlsx';
      final box=context.findRenderObject() as RenderBox?;
      await Share.shareXFiles([XFile.fromData(bytes,mimeType:'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',name:name)],fileNameOverrides:[name],sharePositionOrigin:box==null?null:box.localToGlobal(Offset.zero)&box.size);
    }on ApiFailure catch(e){if(e.status==401){widget.onExpired();return;}if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.message)));}
    catch(_){if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('No se pudo compartir el Excel.')));}
    finally{if(mounted)setState(()=>exporting=false);}
  }

  Future<void> moreOrders() async {
    final cursor=nextCursor;
    if(cursor==null||moreLoading||loading)return;
    final e=epoch,filters=orderFilters;
    setState((){moreLoading=true;pageError=null;});
    try{
      final reply=await widget.api.orders(widget.token,filters,cursor:cursor);
      if(!mounted||e!=epoch)return;
      final incoming=reply.data!;
      setState((){
        final old=rows(data!['orders']);final seen=old.map((o)=>'${o['deviceId']}:${o['localId']}').toSet();
        data={...data!,'orders':[...old,...rows(incoming['orders']).where((o)=>seen.add('${o['deviceId']}:${o['localId']}'))]};
        nextCursor=incoming['nextCursor'] as String?;paged=true;
      });
    }on ApiFailure catch(ex){if(mounted&&e==epoch){if(ex.status==401){widget.onExpired();return;}setState(()=>pageError=ex.message);}}
    catch(_){if(mounted&&e==epoch)setState(()=>pageError='No se pudieron cargar más pedidos.');}
    finally{if(mounted&&e==epoch)setState(()=>moreLoading=false);}
  }
  String orderPeriodLabel(String p)=>const {'all':'Todos los pedidos','today':'Día','yesterday':'Ayer','week':'Semana','month':'Mes','custom':'Rango de fechas'}[p]??p;
  String orderFilterLabel(){
    if(orderPeriod=='custom')return '${dateLabel(dayKey(orderFrom??today))} – ${dateLabel(dayKey(orderTo??today))}';
    if(['today','week','month'].contains(orderPeriod))return '${orderPeriodLabel(orderPeriod)} · ${dateLabel(dayKey(orderAnchor??today))}';
    return orderPeriodLabel(orderPeriod);
  }
  Future<void> filterOrders() async {
    var period=orderPeriod,payment=orderPayment,status=orderStatus;
    var anchor=orderAnchor??today,from=orderFrom??today,to=orderTo??today;
    final number=TextEditingController(text:orderNumber);
    try{
      final applied=await showModalBottomSheet<bool>(context:context,isScrollControlled:true,showDragHandle:true,builder:(ctx)=>StatefulBuilder(builder:(ctx,ss)=>SafeArea(child:SingleChildScrollView(padding:EdgeInsets.fromLTRB(20,0,20,20+MediaQuery.viewInsetsOf(ctx).bottom),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,mainAxisSize:MainAxisSize.min,children:[
        title('Filtrar pedidos'),const SizedBox(height:12),
        DropdownButtonFormField<String>(initialValue:period,decoration:const InputDecoration(labelText:'Período'),items:['all','today','yesterday','week','month','custom'].map((v)=>DropdownMenuItem(value:v,child:Text(orderPeriodLabel(v)))).toList(),onChanged:(v)=>ss(()=>period=v!)),
        if(['today','week','month'].contains(period))OutlinedButton.icon(icon:const Icon(Icons.calendar_month),label:Text(dateLabel(dayKey(anchor))),onPressed:()async{
          final d=await showDatePicker(context:ctx,initialDate:anchor,firstDate:DateTime(2000),lastDate:today);if(d!=null&&ctx.mounted)ss(()=>anchor=d);
        }),
        if(period=='custom')OutlinedButton.icon(icon:const Icon(Icons.date_range),label:Text('${dateLabel(dayKey(from))} – ${dateLabel(dayKey(to))}'),onPressed:()async{
          final range=await showDateRangePicker(context:ctx,initialDateRange:DateTimeRange(start:from,end:to),firstDate:DateTime(2000),lastDate:today);if(range!=null&&ctx.mounted)ss((){from=range.start;to=range.end;});
        }),
        const SizedBox(height:10),TextField(controller:number,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Número de pedido (opcional)')),
        const SizedBox(height:10),DropdownButtonFormField<String>(initialValue:payment,decoration:const InputDecoration(labelText:'Medio de pago'),items:['','Efectivo','Transferencia','Tarjeta'].map((v)=>DropdownMenuItem(value:v,child:Text(v.isEmpty?'Todos':v))).toList(),onChanged:(v)=>ss(()=>payment=v!)),
        const SizedBox(height:10),DropdownButtonFormField<String>(initialValue:status,decoration:const InputDecoration(labelText:'Estado'),items:const [DropdownMenuItem(value:'',child:Text('Todos')),DropdownMenuItem(value:'paid',child:Text('Cobrados')),DropdownMenuItem(value:'voided',child:Text('Anulados'))],onChanged:(v)=>ss(()=>status=v!)),
        const SizedBox(height:14),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Aplicar filtros')),
      ])))));
      if(applied==true&&mounted){
        final raw=number.text.trim();
        if(raw.isNotEmpty&&(!RegExp(r'^\d{1,12}$').hasMatch(raw)||int.parse(raw)<1)){ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Ingresá un número de pedido válido.')));return;}
        setState((){orderPeriod=period;orderAnchor=anchor;orderFrom=from;orderTo=to;orderPayment=payment;orderStatus=status;orderNumber=raw;resetView();});load();
      }
    }finally{number.dispose();}
  }
  Widget orderControls()=>Padding(padding:const EdgeInsets.fromLTRB(16,12,16,5),child:Row(children:[
    Expanded(child:Text(orderFilterLabel(),maxLines:2,style:const TextStyle(color:navy,fontWeight:FontWeight.w800,fontSize:15))),
    OutlinedButton.icon(onPressed:filterOrders,icon:const Icon(Icons.tune,size:18),label:const Text('Filtros')),
    if(orderPeriod!='all'||orderPayment.isNotEmpty||orderStatus.isNotEmpty||orderNumber.isNotEmpty)IconButton(tooltip:'Quitar filtros',onPressed:(){setState((){orderPeriod='all';orderPayment='';orderStatus='';orderNumber='';orderAnchor=null;resetView();});load();},icon:const Icon(Icons.clear)),
  ]));
  void openCurrent(String selectedPeriod){
    setState((){tab=1;period=selectedPeriod;anchor=null;resetView();});load();
  }
  void changePeriod(String next){
    if(period==next)return;
    setState((){period=next;if(anchor!=null&&periodStart(period,anchor!)==periodStart(period,today))anchor=null;resetView();});load();
  }
  void move(int offset){
    final next=shiftPeriod(period,selected,offset);
    final limit=periodStart(period,today);
    if(next.isAfter(limit)||next.isBefore(DateTime(2000)))return;
    setState((){anchor=next==limit?null:next;resetView();});load();
  }
  void goToday(){
    if(anchor==null)return;setState((){anchor=null;resetView();});load();
  }
  Future<void> chooseDate()async{
    final picked=await showDatePicker(context:context,initialDate:selected.isAfter(today)?today:selected,firstDate:DateTime(2000),lastDate:today,helpText:'Elegir fecha');
    if(picked==null||!mounted)return;
    setState((){anchor=periodStart(period,picked)==periodStart(period,today)?null:dateOnly(picked);resetView();});load();
  }
  String periodTitle(){
    final d=selected,start=periodStart(period,d),end=periodEnd(period,d);
    if(period=='today')return '${d.day} de ${months[d.month-1]}';
    if(period=='month')return '${capitalize(months[d.month-1])} ${d.year}';
    return start.month==end.month?'${start.day} - ${end.day} ${shortMonths[end.month-1]}':'${start.day} ${shortMonths[start.month-1]} - ${end.day} ${shortMonths[end.month-1]}';
  }
  String periodSubtitle(){
    final d=selected;
    if(period=='today')return anchor==null?'HOY · ${capitalize(weekdays[d.weekday-1])}':'${capitalize(weekdays[d.weekday-1])} · ${d.year}';
    if(period=='week')return anchor==null?'ESTA SEMANA · LUN A DOM':'SEMANA · ${d.year}';
    return anchor==null?'ESTE MES':'MES CONSULTADO';
  }
  Widget dateControls(){
    final canNext=periodStart(period,selected).isBefore(periodStart(period,today));
    final canPrev=shiftPeriod(period,selected,-1).isAfter(DateTime(1999,12,31));
    return Padding(padding:const EdgeInsets.fromLTRB(16,14,16,8),child:Column(children:[
      Container(padding:const EdgeInsets.all(4),decoration:BoxDecoration(color:const Color(0xffe2ebee),borderRadius:BorderRadius.circular(14)),child:Row(children:[
        for(final pair in const [('today','Día'),('week','Semana'),('month','Mes')]) Expanded(child:InkWell(
          borderRadius:BorderRadius.circular(11),onTap:()=>changePeriod(pair.$1),child:AnimatedContainer(duration:const Duration(milliseconds:150),padding:const EdgeInsets.symmetric(vertical:10),decoration:BoxDecoration(color:period==pair.$1?Colors.white:Colors.transparent,borderRadius:BorderRadius.circular(11)),child:Center(child:Text(pair.$2,style:TextStyle(fontWeight:FontWeight.w800,color:period==pair.$1?navy:muted)))))),
      ])),
      const SizedBox(height:10),
      Container(padding:const EdgeInsets.symmetric(horizontal:4,vertical:10),decoration:BoxDecoration(color:Colors.white,borderRadius:BorderRadius.circular(20),border:Border.all(color:line)),child:Row(children:[
        IconButton.filledTonal(tooltip:'Período anterior',onPressed:canPrev?()=>move(-1):null,icon:const Icon(Icons.chevron_left_rounded,size:30)),
        Expanded(child:InkWell(borderRadius:BorderRadius.circular(12),onTap:chooseDate,child:Column(children:[
          Text(periodSubtitle(),textAlign:TextAlign.center,style:const TextStyle(fontWeight:FontWeight.w700,color:muted,fontSize:11,letterSpacing:.6)),
          const SizedBox(height:5),
          FittedBox(fit:BoxFit.scaleDown,child:Text(periodTitle(),textAlign:TextAlign.center,style:const TextStyle(fontSize:26,fontWeight:FontWeight.w900,color:navy,letterSpacing:-.7))),
          const SizedBox(height:4),const Icon(Icons.calendar_month_outlined,size:15,color:muted),
        ]))),
        IconButton.filledTonal(tooltip:'Período siguiente',onPressed:canNext?()=>move(1):null,icon:const Icon(Icons.chevron_right_rounded,size:30)),
      ])),
      if(anchor!=null)TextButton.icon(onPressed:goToday,icon:const Icon(Icons.today_outlined,size:17),label:const Text('Volver al período actual')),
    ]));
  }
  Widget status(Map<String,dynamic> d)=>Padding(padding:const EdgeInsets.only(bottom:12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Row(children:[
      Icon(error==null?Icons.cloud_done_outlined:Icons.cloud_off_outlined,size:18,color:error==null?teal:red),
      const SizedBox(width:7),Expanded(child:Text(error==null?'Consulta actualizada${checkedAt==null?'':' · ${localTime(checkedAt!.toUtc().toIso8601String())}'}':'Sin conexión. Mostrando la última consulta.',style:TextStyle(color:error==null?teal:red,fontSize:12,fontWeight:FontWeight.w700))),
    ]),
    const SizedBox(height:3),
    Text('Último movimiento recibido: ${localTime(d['lastReceivedAt'] as String?)}',style:const TextStyle(color:muted,fontSize:11)),
  ]));
  void openCashShifts(){
    Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>OwnerCashShifts(api:widget.api,token:widget.token,onExpired:widget.onExpired)));
  }
  @override Widget build(BuildContext context){
    final d=data;
    return Scaffold(
      appBar:AppBar(title:Row(children:[
        const BrandMark(),const SizedBox(width:10),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          const Text('LB Gastro',style:TextStyle(fontSize:20,fontWeight:FontWeight.w900,letterSpacing:-.5)),
          Text(businessName??'Administración',style:const TextStyle(color:Color(0xffbfd0db),fontSize:12),maxLines:1,overflow:TextOverflow.ellipsis),
        ])),
      ]),actions:[
        IconButton(tooltip:'Actualizar',onPressed:loading?null:()=>load(force:true),icon:const Icon(Icons.refresh_rounded)),
        PopupMenuButton<String>(tooltip:'Cuenta',onSelected:(action)async{if(action=='shifts'){openCashShifts();}else if(action=='export'){await exportOwnerExcel();}else if(action=='logout'){widget.onLogout();}else if(await passwordDialog(context,widget.api,widget.token)&&mounted){widget.onLogout();}},itemBuilder:(context)=>const [PopupMenuItem(value:'shifts',child:Text('Turnos de caja')),PopupMenuItem(value:'export',child:Text('Exportar ventas a Excel')),PopupMenuItem(value:'password',child:Text('Cambiar contraseña')),PopupMenuItem(value:'logout',child:Text('Cerrar sesión'))]),
      ]),
      bottomNavigationBar:NavigationBar(selectedIndex:tab,onDestinationSelected:changeTab,destinations:[
        const NavigationDestination(icon:Icon(Icons.dashboard_outlined),selectedIcon:Icon(Icons.dashboard_rounded),label:'General'),
        const NavigationDestination(icon:Icon(Icons.bar_chart_outlined),selectedIcon:Icon(Icons.bar_chart_rounded),label:'Ventas'),
        const NavigationDestination(icon:Icon(Icons.receipt_long_outlined),selectedIcon:Icon(Icons.receipt_long_rounded),label:'Pedidos'),
        NavigationDestination(icon:Badge(isLabelVisible:unread>0,label:Text(unread>99?'99+':'$unread'),child:const Icon(Icons.notifications_outlined)),selectedIcon:const Icon(Icons.notifications),label:'Avisos'),
        const NavigationDestination(icon:Icon(Icons.inventory_2_outlined),selectedIcon:Icon(Icons.inventory_2),label:'Stock'),
      ]),
      body:SafeArea(child:tab==3?notificationsContent():Column(children:[
        if(tab==1)dateControls(),
        if(orderTab)orderControls(),
        if(loading)const LinearProgressIndicator(minHeight:2,color:mint),
        Expanded(child:d==null?Center(child:Padding(padding:const EdgeInsets.all(24),child:Column(mainAxisSize:MainAxisSize.min,children:[
          if(loading)const CircularProgressIndicator()else...[
            const Icon(Icons.cloud_off_outlined,size:44,color:muted),const SizedBox(height:12),Text(error??'Sin información disponible',textAlign:TextAlign.center),const SizedBox(height:12),FilledButton(onPressed:()=>load(force:true),child:const Text('Reintentar')),
          ]
        ]))):RefreshIndicator(onRefresh:()=>load(force:true),child:ListView(
          padding:const EdgeInsets.fromLTRB(16,14,16,26),physics:const AlwaysScrollableScrollPhysics(),children:[
            if(tab!=4)status(d),
            if(tab==4&&error!=null)Text('Sin conexión. Mostrando la última consulta.',style:const TextStyle(color:red)),
            if(general)...[
              const SizedBox(height:10),
              OutlinedButton.icon(onPressed:openCashShifts,icon:const Icon(Icons.schedule_outlined),label:const Text('Resumen por turnos de caja')),
              const SizedBox(height:10),
            ],
            if(tab==4)...inventoryContent(d)else if(general)...overviewContent(d)else if(tab==1)...reportContent(d)else...ordersContent(d),
          ]))),
      ]))
    );
  }
  Widget panel(Widget child,{Color? background})=>Material(color:background??Colors.white,shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(22),side:background==null?const BorderSide(color:line):BorderSide.none),child:Padding(padding:const EdgeInsets.all(17),child:child));
  Widget title(String text)=>Text(text,style:const TextStyle(fontWeight:FontWeight.w800,fontSize:19,color:navy,letterSpacing:-.4));
  Widget subtitle(String text)=>Text(text,style:const TextStyle(fontSize:12,color:muted));
  Widget moneyValue(num amount,{double size=28,Color color=navy})=>FittedBox(fit:BoxFit.scaleDown,alignment:Alignment.centerLeft,child:Text(money(amount),style:TextStyle(fontSize:size,color:color,fontWeight:FontWeight.w900,letterSpacing:-.8)));
  Widget metric(String label,String valueText,IconData icon,{VoidCallback? onTap})=>InkWell(onTap:onTap,borderRadius:BorderRadius.circular(22),child:panel(Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Row(children:[Icon(icon,color:teal,size:21),const Spacer(),if(onTap!=null)const Icon(Icons.chevron_right,color:muted,size:20)]),
    const SizedBox(height:9),FittedBox(fit:BoxFit.scaleDown,alignment:Alignment.centerLeft,child:Text(valueText,style:const TextStyle(fontWeight:FontWeight.w900,fontSize:24,color:navy,letterSpacing:-.6))),
    const SizedBox(height:5),Text(label,style:const TextStyle(color:muted,fontSize:12,fontWeight:FontWeight.w600)),
  ])));
  String comparisonRange(Map<String,dynamic> c)=>c['from']==c['to']?dateLabel(c['from'].toString()):'${shortDate(c['from'].toString())} - ${shortDate(c['to'].toString())}';
  Widget delta(Map<String,dynamic> c,{bool dark=false}){
    final pct=c['revenueDeltaPct'] as num?;
    final up=pct!=null&&pct>=0;
    final color=pct==null?(dark?const Color(0xffc9d9e2):muted):up?(dark?const Color(0xff65edbd):teal):(dark?const Color(0xffffa8a8):red);
    final label=pct==null?'Sin base para comparar':"${up?'+':''}${pct.toStringAsFixed(1).replaceAll('.',',')}%";
    final back=dark?navyLight:pct==null?paper:up?const Color(0xffe4f6ee):const Color(0xfffbe9e9);
    return Container(padding:const EdgeInsets.symmetric(horizontal:10,vertical:6),decoration:BoxDecoration(color:back,borderRadius:BorderRadius.circular(9)),child:Row(mainAxisSize:MainAxisSize.min,children:[
      Icon(pct==null?Icons.remove_rounded:up?Icons.trending_up_rounded:Icons.trending_down_rounded,size:17,color:color),const SizedBox(width:5),Text(label,style:TextStyle(color:color,fontWeight:FontWeight.w800,fontSize:12)),
    ]));
  }
  Widget revenueHero(String label,Map<String,dynamic> d,{String? note}){
    final c=object(d['comparison']);
    return Container(padding:const EdgeInsets.all(22),decoration:BoxDecoration(color:navy,borderRadius:BorderRadius.circular(24)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Row(children:[const Icon(Icons.payments_outlined,color:mint,size:22),const SizedBox(width:8),Expanded(child:Text(label,style:const TextStyle(color:Color(0xffc8dbe3),fontSize:15,fontWeight:FontWeight.w600)))]),
      const SizedBox(height:13),moneyValue(value(d,'revenueCents'),size:42,color:Colors.white),
      const SizedBox(height:7),Text('${value(d,'orderCount')} pedidos cobrados · excluye anulados',style:const TextStyle(color:Color(0xffb9cbd5),fontSize:12)),
      if(c.isNotEmpty)...[
        const SizedBox(height:14),Wrap(spacing:10,runSpacing:6,crossAxisAlignment:WrapCrossAlignment.center,children:[
          delta(c,dark:true),Text('Anterior: ${money(value(c,'revenueCents'))}',style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w700,fontSize:13)),
        ]),
        const SizedBox(height:7),Text('Comparación: ${comparisonRange(c)}${c['currentPartial']==true?' · hoy parcial':''}',style:const TextStyle(color:Color(0xffb9cbd5),fontSize:11)),
      ],
      if(note!=null)...[const SizedBox(height:7),Text(note,style:const TextStyle(color:Color(0xffb9cbd5),fontSize:11))],
    ]));
  }
  Widget projectionCard(Map<String,dynamic> p){
    final estimate=p['estimateCents'] as num?,actual=value(p,'actualCents'),avg=p['averageCents'] as num?;
    return panel(Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Row(children:[const Icon(Icons.trending_up_rounded,color:teal,size:27),const SizedBox(width:8),Expanded(child:title('Proyección de cierre de mes'))]),
      const SizedBox(height:12),
      if(estimate==null)...[
        const Text('Datos insuficientes',style:TextStyle(fontSize:22,fontWeight:FontWeight.w900,color:navy)),
        const SizedBox(height:5),subtitle('La estimación estará disponible cuando haya al menos un día calendario completo con historial registrado.'),
      ]else...[
        moneyValue(estimate,size:35),
        const Text('Estimación, no venta confirmada',style:TextStyle(color:teal,fontWeight:FontWeight.w700,fontSize:12)),
        const SizedBox(height:16),
        Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[subtitle('Ya vendido'),Flexible(child:Text(money(actual),textAlign:TextAlign.end,style:const TextStyle(fontWeight:FontWeight.w800,color:navy)))]),
        const SizedBox(height:7),LinearProgressIndicator(value:estimate<=0?0:(actual/estimate).clamp(0,1).toDouble(),minHeight:9,borderRadius:BorderRadius.circular(5),backgroundColor:paper,color:mint),
        const SizedBox(height:13),
        Row(children:[Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[subtitle('Promedio diario observado'),const SizedBox(height:4),moneyValue(avg??0,size:21)])),const SizedBox(width:14),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[subtitle('Días restantes'),const SizedBox(height:4),Text(value(p,'remainingDays').toString(),style:const TextStyle(fontWeight:FontWeight.w900,fontSize:21,color:navy))]))]),
        const SizedBox(height:12),const Divider(color:line,height:1),const SizedBox(height:10),
        subtitle('Ventas acumuladas + promedio de ${value(p,'observedDays')} días completos × días restantes. Incluye días sin ventas; no estima lo que falta vender hoy. Depende de los datos sincronizados.'),
      ],
    ]));
  }
  Widget chartCard(String heading,List<Map<String,dynamic>> points,{bool hourly=false,Map<String,dynamic>? bestDay}){
    final maxRevenue=points.fold<num>(0,(max,x)=>value(x,'revenueCents')>max?value(x,'revenueCents'):max);
    String caption(Map<String,dynamic> p)=>hourly?'${p['hour'].toString().padLeft(2,'0')} h':shortDate(p['day'].toString());
    final labels=points.isEmpty?<String>[]:points.length==1?[caption(points.first)]:[caption(points.first),if(points.length>2)caption(points[points.length~/2]),caption(points.last)];
    return panel(Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      title(heading),const SizedBox(height:6),
      if(bestDay!=null&&bestDay.isNotEmpty)subtitle('Mejor día: ${shortDate(bestDay['day'].toString())} · ${money(value(bestDay,'revenueCents'))}'),
      const SizedBox(height:16),
      if(maxRevenue<=0)const SizedBox(height:90,child:Center(child:Text('Sin ventas en este período.',style:TextStyle(color:muted))))
      else...[
        Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[subtitle('Máximo'),Text(money(maxRevenue),style:const TextStyle(fontWeight:FontWeight.w700,color:navy,fontSize:12))]),
        const SizedBox(height:6),
        SizedBox(height:116,child:Container(decoration:const BoxDecoration(border:Border(bottom:BorderSide(color:line))),child:Row(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          for(final p in points)Expanded(child:Tooltip(message:'${caption(p)} · ${money(value(p,'revenueCents'))} · ${value(p,'orderCount')} pedidos',child:Padding(padding:EdgeInsets.symmetric(horizontal:points.length>20?1:3),child:Align(alignment:Alignment.bottomCenter,child:FractionallySizedBox(heightFactor:(value(p,'revenueCents')/maxRevenue).clamp(0,1).toDouble(),widthFactor:1,child:DecoratedBox(decoration:BoxDecoration(color:value(p,'revenueCents')==maxRevenue?teal:const Color(0xff78d8ba),borderRadius:const BorderRadius.vertical(top:Radius.circular(4))))))))),
        ]))),
        const SizedBox(height:7),Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:labels.map((l)=>Text(l,style:const TextStyle(color:muted,fontSize:11))).toList()),
        const SizedBox(height:4),
        subtitle('Mantené presionada una barra para consultar su importe y pedidos.'),
      ],
    ]));
  }
  Widget payments(Map<String,dynamic> d){
    final methods=rows(d['methods']),revenue=value(d,'revenueCents');
    return panel(Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      title('Medios de pago'),const SizedBox(height:13),
      for(final method in ['Efectivo','Transferencia','Tarjeta']) ...[
        Builder(builder:(context){
          final amount=methods.where((m)=>m['name']==method).fold<num>(0,(s,m)=>s+value(m,'amountCents'));
          return Padding(padding:const EdgeInsets.only(bottom:12),child:Column(children:[
            Row(children:[Expanded(child:Text(method,style:const TextStyle(fontWeight:FontWeight.w600,color:ink))),Text(money(amount),style:const TextStyle(fontWeight:FontWeight.w800,color:navy))]),
            const SizedBox(height:6),LinearProgressIndicator(value:revenue<=0?0:(amount/revenue).clamp(0,1).toDouble(),minHeight:7,backgroundColor:paper,color:teal,borderRadius:BorderRadius.circular(5)),
          ]));
        }),
      ]
    ]));
  }
  Widget products(List<Map<String,dynamic>> products,{int limit=15}){
    return panel(Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      title('Productos más vendidos'),const SizedBox(height:8),
      if(products.isEmpty)const Padding(padding:EdgeInsets.symmetric(vertical:12),child:Text('Todavía no hay ventas.',style:TextStyle(color:muted))),
      for(final p in products.take(limit))ListTile(contentPadding:EdgeInsets.zero,title:Text(p['name'].toString(),style:const TextStyle(fontWeight:FontWeight.w700,color:ink)),subtitle:Text(money(value(p,'revenueCents')),style:const TextStyle(color:muted)),trailing:Container(padding:const EdgeInsets.symmetric(horizontal:10,vertical:5),decoration:BoxDecoration(color:const Color(0xffe3f6ee),borderRadius:BorderRadius.circular(8)),child:Text('${value(p,'units')} u.',style:const TextStyle(fontWeight:FontWeight.w800,color:teal)))),
    ]));
  }
  List<Widget> overviewContent(Map<String,dynamic> d){
    final month=object(d['month']),week=object(d['week']),day=object(d['today']),p=object(d['projection']);
    final monthDate=DateTime.tryParse(month['from']?.toString()??'')??today;
    return [
      title('Resumen general'),const SizedBox(height:4),subtitle('${capitalize(months[monthDate.month-1])} ${monthDate.year}'),const SizedBox(height:12),
      revenueHero('Ventas de ${months[monthDate.month-1]}',month),
      const SizedBox(height:12),
      projectionCard(p),
      const SizedBox(height:12),
      Row(children:[Expanded(child:metric('Ventas de hoy',money(value(day,'revenueCents')),Icons.today_outlined,onTap:()=>openCurrent('today'))),const SizedBox(width:10),Expanded(child:metric('Esta semana',money(value(week,'revenueCents')),Icons.date_range_outlined,onTap:()=>openCurrent('week')))]),
      const SizedBox(height:10),
      Row(children:[Expanded(child:metric('Pedidos del mes',value(month,'orderCount').toString(),Icons.receipt_long_outlined,onTap:()=>openCurrent('month'))),const SizedBox(width:10),Expanded(child:metric('Ticket promedio',money(value(month,'averageCents')),Icons.insights_outlined,onTap:()=>openCurrent('month')))]),
      const SizedBox(height:12),
      chartCard('Evolución de ventas del mes',rows(d['daily']),bestDay:object(d['bestDay'])),
      const SizedBox(height:12),
      payments({...d,'revenueCents':value(month,'revenueCents')}),
      const SizedBox(height:12),products(rows(d['products']),limit:5),
    ];
  }
  List<Widget> reportContent(Map<String,dynamic> d)=>[
    revenueHero('Ventas registradas',d),
    if(d['from'] is String && d['to'] is String)...[
      const SizedBox(height:12),
      SalesShiftBreakdown(
        key:ValueKey("shifts:${d['from']}:${d['to']}"),
        api:widget.api,token:widget.token,
        from:d['from'] as String,to:d['to'] as String,onExpired:widget.onExpired,
      ),
    ],
    const SizedBox(height:12),
    Row(children:[Expanded(child:metric('Pedidos',value(d,'orderCount').toString(),Icons.receipt_long_outlined)),const SizedBox(width:10),Expanded(child:metric('Ticket promedio',money(value(d,'averageCents')),Icons.insights_outlined))]),
    const SizedBox(height:10),
    Row(children:[Expanded(child:metric('Unidades',value(d,'units').toString(),Icons.shopping_bag_outlined)),const SizedBox(width:10),Expanded(child:metric('Anulados',value(d,'voidedCount').toString(),Icons.cancel_outlined))]),
    const SizedBox(height:12),
    chartCard(period=='today'?'Ventas por hora':'Ventas por día',rows(d[period=='today'?'hourly':'daily']),hourly:period=='today'),
    const SizedBox(height:12),
    payments(d),const SizedBox(height:12),products(rows(d['products'])),
  ];
  List<Widget> ordersContent(Map<String,dynamic> d){
    final recent=rows(d['orders']);
    return [
      title('Pedidos'),subtitle('${recent.length} pedidos cargados${paged?' · actualizá para ver los últimos':''}'),const SizedBox(height:13),
      if(recent.isEmpty)panel(const Text('Todavía no hay pedidos recibidos en este período.')),
      for(final o in recent)Padding(padding:const EdgeInsets.only(bottom:10),child:InkWell(borderRadius:BorderRadius.circular(22),onTap:()=>details(o),child:panel(Row(children:[
        Container(padding:const EdgeInsets.all(12),decoration:BoxDecoration(color:const Color(0xffe4f5ef),borderRadius:BorderRadius.circular(12)),child:Text('#${o['number'].toString().padLeft(3,'0')}',style:const TextStyle(color:teal,fontWeight:FontWeight.w900))),
        const SizedBox(width:10),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(localTime(o['createdAt'] as String?),style:const TextStyle(fontWeight:FontWeight.w700,color:ink)),
          Text('${o['payment']}${o['status']=='voided'?' · ANULADO':''}',style:TextStyle(color:o['status']=='voided'?red:muted,fontSize:12)),
        ])),ConstrainedBox(constraints:const BoxConstraints(maxWidth:105),child:FittedBox(fit:BoxFit.scaleDown,alignment:Alignment.centerRight,child:Text(money(value(o,'totalCents')),style:const TextStyle(fontWeight:FontWeight.w800,color:navy)))),const Icon(Icons.chevron_right,color:muted)
      ])))),
      if(pageError!=null)Padding(padding:const EdgeInsets.all(8),child:Text(pageError!,style:const TextStyle(color:red))),
      if(nextCursor!=null)FilledButton.icon(onPressed:moreLoading||loading?null:moreOrders,icon:const Icon(Icons.expand_more),label:Text(moreLoading?'Cargando…':'Cargar 50 pedidos más')),
    ];
  }
  void details(Map<String,dynamic> o){
    showModalBottomSheet<void>(
      context:context,isScrollControlled:true,showDragHandle:true,backgroundColor:paper,
      builder:(context)=>OwnerSaleTicket(business:businessName??'Mi negocio',order:o),
    );
  }
}

class OwnerCashShifts extends StatefulWidget {
  const OwnerCashShifts({super.key,required this.api,required this.token,required this.onExpired});
  final OwnerApi api;
  final String token;
  final VoidCallback onExpired;
  @override State<OwnerCashShifts> createState()=>_OwnerCashShiftsState();
}
class _OwnerCashShiftsState extends State<OwnerCashShifts> with WidgetsBindingObserver{
  DateTime? anchor,serverDay;
  DateTime get today=>serverDay??argentinaToday();
  DateTime get day=>anchor??today;
  Map<String,dynamic>? data;
  bool loading=false,foreground=true;
  String? error;
  int generation=0;
  Timer? timer;
  @override void initState(){super.initState();WidgetsBinding.instance.addObserver(this);load();timer=Timer.periodic(const Duration(seconds:15),(_){if(foreground&&anchor==null&&!loading&&(ModalRoute.of(context)?.isCurrent??false))load();});}
  @override void dispose(){timer?.cancel();WidgetsBinding.instance.removeObserver(this);super.dispose();}
  @override void didChangeAppLifecycleState(AppLifecycleState state){foreground=state==AppLifecycleState.resumed;if(foreground&&!loading)load();}
  Future<void> load()async{
    if(!mounted)return;
    final id=++generation,requested=dayKey(day);
    setState(()=>loading=true);
    try{
      final result=await widget.api.cashShifts(widget.token,requested);
      if(!mounted||id!=generation)return;
      setState((){data=result;error=null;final parsed=DateTime.tryParse(result['serverDay'] as String? ??'');if(parsed!=null)serverDay=dateOnly(parsed);});
    }on ApiFailure catch(e){
      if(!mounted||id!=generation)return;
      if(e.status==401){Navigator.of(context).pop();widget.onExpired();return;}
      setState(()=>error=e.status==404?'Actualizá el backend para consultar los turnos.':e.message);
    }catch(_){if(mounted&&id==generation)setState(()=>error='No pudimos consultar los turnos.');}
    finally{if(mounted&&id==generation)setState(()=>loading=false);}
  }
  void choose(DateTime? d){
    setState((){anchor=d==null||dayKey(d)==dayKey(today)?null:d;data=null;error=null;});
    load();
  }
  String timeAt(Object? ms,{bool full=false}){
    if(ms is! num)return '—';
    final d=DateTime.fromMillisecondsSinceEpoch(ms.toInt(),isUtc:true).subtract(const Duration(hours:3));
    String pad(int n)=>n.toString().padLeft(2,'0');
    return '${full?'${pad(d.day)}/${pad(d.month)} · ':''}${pad(d.hour)}:${pad(d.minute)}';
  }
  Widget amount(String label,num n,{bool strong=false,Color? color})=>Padding(padding:const EdgeInsets.symmetric(vertical:4),child:Row(children:[
    Expanded(child:Text(label,style:TextStyle(fontWeight:strong?FontWeight.w700:FontWeight.w400))),Text(money(n),style:TextStyle(fontWeight:strong?FontWeight.w800:FontWeight.w500,color:color??ink)),
  ]));
  Widget turn(Map<String,dynamic> s){
    final closed=s['closedAt']!=null;
    final revenue=value(s,'cashCents')+value(s,'cardCents')+value(s,'transferCents');
    final expected=value(s,'openingCents')+value(s,'cashCents')+value(s,'cashInCents')-value(s,'cashOutCents');
    final diff=value(s,'countedCents')-expected;
    final overdue=!closed&&DateTime.now().millisecondsSinceEpoch>=value(s,'windowEnd');
    return Container(margin:const EdgeInsets.only(bottom:12),padding:const EdgeInsets.all(16),decoration:BoxDecoration(color:Colors.white,border:Border.all(color:line),borderRadius:BorderRadius.circular(19)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Row(children:[Expanded(child:Text('${s['name']} · ${timeAt(s['windowStart'])}–${timeAt(s['windowEnd'])}',style:const TextStyle(fontWeight:FontWeight.w800,fontSize:17))),
        Text(closed?'CERRADO':overdue?'PENDIENTE':'ABIERTO',style:TextStyle(fontWeight:FontWeight.w700,fontSize:11,color:overdue?red:teal))]),
      Text('Responsable: ${s['responsible']}',style:const TextStyle(color:muted)),Text('Equipo: ${s['deviceId']}',style:const TextStyle(color:muted,fontSize:11)),
      Text('Apertura ${timeAt(s['openedAt'],full:true)}${closed?' · Cierre ${timeAt(s['closedAt'],full:true)}':''}',style:const TextStyle(color:muted,fontSize:12)),
      const Divider(),const Text('Ventas del turno',style:TextStyle(color:muted)),Text(money(revenue),style:const TextStyle(fontWeight:FontWeight.w900,fontSize:29,color:navy)),
      Text('${value(s,'paidCount')} pedidos · ${value(s,'voidedCount')} anulados',style:const TextStyle(color:muted,fontSize:12)),
      amount('Efectivo',value(s,'cashCents')),amount('Tarjeta',value(s,'cardCents')),amount('Transferencia',value(s,'transferCents')),
      const Divider(),amount('Fondo inicial',value(s,'openingCents')),amount('Ingresos de caja',value(s,'cashInCents')),amount('Retiros de caja',value(s,'cashOutCents')),
      amount('Efectivo esperado',expected,strong:true),
      if(closed)...[amount('Efectivo contado',value(s,'countedCents')),
        amount(diff<0?'Faltante de caja':diff>0?'Sobrante de caja':'Caja cuadrada',diff.abs(),strong:true,color:diff<0?red:diff>0?const Color(0xff986416):teal),
        if((s['closingNote']??'').toString().isNotEmpty)Text('Observación: ${s['closingNote']}',style:const TextStyle(color:muted))],
      if(!closed)const Text('El efectivo contado se registra al cerrar el turno.',style:TextStyle(color:muted,fontSize:12)),
      shiftProductUnits(summarizeShiftProducts([s])),
      const SizedBox(height:8),Text('Recibido: ${localTime(s['receivedAt'] as String?)}',style:const TextStyle(color:muted,fontSize:11)),
    ]));
  }
  @override Widget build(BuildContext context){
    final items=rows(data?['items']);
    return Scaffold(appBar:AppBar(title:const Text('Turnos de caja'),actions:[IconButton(tooltip:'Actualizar',onPressed:loading?null:load,icon:const Icon(Icons.refresh))]),
      body:SafeArea(child:Column(children:[
        Padding(padding:const EdgeInsets.all(14),child:Row(children:[
          IconButton(tooltip:'Día anterior',onPressed:()=>choose(DateTime(day.year,day.month,day.day-1)),icon:const Icon(Icons.chevron_left)),
          Expanded(child:TextButton(onPressed:()async{
            final selected=await showDatePicker(context:context,firstDate:DateTime(2020),lastDate:today,initialDate:day);
            if(mounted&&selected!=null)choose(selected);
          },child:Text(dayKey(day)==dayKey(today)?'Hoy · ${dateLabel(dayKey(day))}':dateLabel(dayKey(day)),style:const TextStyle(fontWeight:FontWeight.w800,fontSize:17)))),
          IconButton(tooltip:'Día siguiente',onPressed:dayKey(day)==dayKey(today)?null:()=>choose(DateTime(day.year,day.month,day.day+1)),icon:const Icon(Icons.chevron_right)),
        ])),
        if(loading)const LinearProgressIndicator(minHeight:2),
        Expanded(child:RefreshIndicator(onRefresh:load,child:ListView(padding:const EdgeInsets.fromLTRB(16,0,16,24),physics:const AlwaysScrollableScrollPhysics(),children:[
          if(data!=null)Text(data!['business']?.toString()??'',style:const TextStyle(fontSize:18,fontWeight:FontWeight.w800)),
          const Text('Cajas independientes · según el día de inicio del turno. Los cierres no se reescriben por anulaciones posteriores.',style:TextStyle(color:muted,fontSize:12)),
          if(error!=null)...[const SizedBox(height:10),Text(error!,style:const TextStyle(color:red))],
          const SizedBox(height:10),
          if(data!=null&&items.isEmpty)const Text('Todavía no hay turnos sincronizados para este día.'),
          ...items.map(turn),
          if(data?['truncated']==true)const Text('Se muestran hasta 100 turnos de este día. Contactá a soporte para el histórico completo.'),
        ]))),
      ])));
  }
}
