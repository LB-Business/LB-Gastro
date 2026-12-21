// Firebase setup is intentionally opt-in at build time. In-app inbox works
// without Firebase and no service-account credentials ever enter this app.
import 'dart:async';
import 'dart:io';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'api.dart';

class OwnerPush {
  OwnerPush(this.api,this.session,{required this.onEvent});
  final OwnerApi api;
  final String session;
  final void Function(bool opened) onEvent;
  static const configured=bool.fromEnvironment('GASTRO_PUSH_ENABLED');
  static Future<FirebaseApp>? _setup;
  static Future<FirebaseApp> _initialize(){
    return _setup??=Firebase.initializeApp(options:FirebaseOptions(
      apiKey:Platform.isIOS?const String.fromEnvironment('GASTRO_FCM_IOS_API_KEY'):const String.fromEnvironment('GASTRO_FCM_ANDROID_API_KEY'),
      appId:Platform.isIOS?const String.fromEnvironment('GASTRO_FCM_IOS_APP_ID'):const String.fromEnvironment('GASTRO_FCM_ANDROID_APP_ID'),
      messagingSenderId:const String.fromEnvironment('GASTRO_FCM_SENDER_ID'),
      projectId:const String.fromEnvironment('GASTRO_FCM_PROJECT_ID'),
      iosBundleId:Platform.isIOS?const String.fromEnvironment('GASTRO_FCM_IOS_BUNDLE_ID',defaultValue:'com.lbcodeworks.lbgastro'):null,
    )).then<FirebaseApp>((app)=>app,onError:(Object e,StackTrace st){
      _setup=null;
      Error.throwWithStackTrace(e,st);
    });
  }
  StreamSubscription<String>? _refresh;
  StreamSubscription<RemoteMessage>? _foreground,_opened;
  bool _disposed=false,_starting=false;
  bool registered=false;
  String? lastError;
  static const _nativeTimeout=Duration(seconds:10);
  static const _permissionTimeout=Duration(seconds:35);

  // Do not let a plugin callback after successful server registration keep
  // the activation button spinning. Native extras are deliberately detached.
  void _afterRegistration(FirebaseMessaging m){
    if(_disposed)return;
    try{
      _refresh??=m.onTokenRefresh.listen((token){
        if(!_disposed)unawaited(api.registerPush(session,token).catchError((Object _){}));
      },onError:(Object _){});
      _foreground??=FirebaseMessaging.onMessage.listen((_){if(!_disposed)onEvent(false);},onError:(Object _){});
      _opened??=FirebaseMessaging.onMessageOpenedApp.listen((_){if(!_disposed)onEvent(true);},onError:(Object _){});
    }catch(_){}
    if(Platform.isIOS){
      unawaited(Future<void>(()async{
        try{await m.setForegroundNotificationPresentationOptions(alert:true,badge:true,sound:true).timeout(_nativeTimeout);}catch(_){}
      }));
    }
    unawaited(Future<void>(()async{
      try{
        final message=await m.getInitialMessage().timeout(_nativeTimeout);
        if(message!=null&&!_disposed)onEvent(true);
      }catch(_){}
    }));
  }

  Future<bool> start({bool ask=false})async{
    if(!configured||(!Platform.isAndroid&&!Platform.isIOS)||_disposed||_starting)return registered;
    _starting=true;
    lastError=null;
    var stage='iniciar Firebase';
    try{
      await _initialize().timeout(_nativeTimeout);
      if(_disposed)return false;
      final m=FirebaseMessaging.instance;
      stage='consultar permisos de notificaciones';
      final permission=ask
        ?await m.requestPermission(alert:true,badge:true,sound:true).timeout(_permissionTimeout)
        :await m.getNotificationSettings().timeout(_nativeTimeout);
      if(_disposed)return false;
      if(![AuthorizationStatus.authorized,AuthorizationStatus.provisional].contains(permission.authorizationStatus)){
        registered=false;
        lastError='Permití las notificaciones en los ajustes del teléfono.';
        return false;
      }
      if(Platform.isIOS){
        stage='obtener el token APNs de Apple';
        String? apns;
        final deadline=DateTime.now().add(const Duration(seconds:25));
        while(apns==null&&!_disposed&&DateTime.now().isBefore(deadline)){
          apns=await m.getAPNSToken().timeout(const Duration(seconds:3));
          if(apns==null)await Future<void>.delayed(const Duration(milliseconds:500));
        }
        if(apns==null||_disposed){
          lastError='Apple no entregó el token APNs. Revisá la configuración push de iOS.';
          return false;
        }
      }
      stage='obtener el token de Firebase (FCM)';
      final token=await m.getToken().timeout(const Duration(seconds:15));
      if(token==null||token.isEmpty||_disposed){
        lastError='Firebase no entregó el token FCM.';
        return false;
      }
      stage='registrar el teléfono en LB Gastro';
      await api.registerPush(session,token).timeout(const Duration(seconds:25));
      if(_disposed)return false;
      registered=true;
      _afterRegistration(m);
      return true;
    }on TimeoutException{
      lastError='Se agotó el tiempo al $stage. Intentá nuevamente.';
      return false;
    }on FirebaseException catch(e){
      lastError='No se pudo $stage (Firebase: ${e.code}).';
      return false;
    }on ApiFailure catch(e){
      lastError='No se pudo $stage (servidor: ${e.status}).';
      return false;
    }catch(_){
      lastError='No se pudo $stage.';
      return false;
    }finally{_starting=false;}
  }
  void dispose(){_disposed=true;_refresh?.cancel();_foreground?.cancel();_opened?.cancel();}
  static Future<void> clearLocal()async {
    if(!configured||(!Platform.isAndroid&&!Platform.isIOS))return;
    try{await _initialize();await FirebaseMessaging.instance.deleteToken();}catch(_){}
  }
}
