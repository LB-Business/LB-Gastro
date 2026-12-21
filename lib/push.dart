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
    ));
  }
  StreamSubscription<String>? _refresh;
  StreamSubscription<RemoteMessage>? _foreground,_opened;
  bool _disposed=false,_starting=false;
  bool registered=false; String? lastError;
  Future<bool> start({bool ask=false})async{
    if(!configured||(!Platform.isAndroid&&!Platform.isIOS)||_disposed||_starting)return registered;
    _starting=true; lastError=null; var stage="Firebase";
    try{
      await _initialize();
      if(_disposed)return false;
      final m=FirebaseMessaging.instance;
      stage="Permisos"; final permission=ask?await m.requestPermission(alert:true,badge:true,sound:true):await m.getNotificationSettings();
      if(_disposed)return false;
      if(![AuthorizationStatus.authorized,AuthorizationStatus.provisional].contains(permission.authorizationStatus))return false;
      if(Platform.isIOS){
        stage="APNs"; String? apns;
        for(var i=0;i<60&&apns==null&&!_disposed;i++){
          apns=await m.getAPNSToken();
          if(apns==null)await Future<void>.delayed(const Duration(milliseconds:500));
        }
        if(apns==null||_disposed){lastError="APNs: Apple no entrego el token";return false;}
      }
      stage="FCM"; final token=await m.getToken();
      if(token==null||_disposed)return false;
      stage="VPS"; await api.registerPush(session,token);
      if(_disposed)return false;
      registered=true;
      if(Platform.isIOS)await m.setForegroundNotificationPresentationOptions(alert:true,badge:true,sound:true);
      _refresh??=m.onTokenRefresh.listen((token){if(!_disposed)unawaited(api.registerPush(session,token).catchError((Object _){}));});
      _foreground??=FirebaseMessaging.onMessage.listen((_){if(!_disposed)onEvent(false);});
      _opened??=FirebaseMessaging.onMessageOpenedApp.listen((_){if(!_disposed)onEvent(true);});
      final message=await m.getInitialMessage();
      if(message!=null&&!_disposed)onEvent(true);
      return true;
    }on FirebaseException catch(e){lastError="$stage: ${e.code}";return false;} on ApiFailure catch(e){lastError="$stage: HTTP ${e.status}";return false;} catch(e){lastError="$stage: ${e.runtimeType}";return false;}finally{_starting=false;}
  }
  void dispose(){_disposed=true;_refresh?.cancel();_foreground?.cancel();_opened?.cancel();}
  static Future<void> clearLocal()async {
    if(!configured||(!Platform.isAndroid&&!Platform.isIOS))return;
    try{await _initialize();await FirebaseMessaging.instance.deleteToken();}catch(_){}
  }
}
