import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

class RememberedSession {
  const RememberedSession(this.username,this.token,this.expiresAt);
  final String username,token;
  final DateTime expiresAt;
  bool get expired=>!expiresAt.isAfter(DateTime.now());
  String encode()=>jsonEncode({'username':username,'token':token,'expiresAt':expiresAt.toUtc().toIso8601String()});
  static RememberedSession decode(String raw) {
    final m=jsonDecode(raw) as Map<String,dynamic>;
    return RememberedSession(m['username'] as String,m['token'] as String,DateTime.parse(m['expiresAt'] as String));
  }
}

/// Stores a revocable server session, never the owner's password.
/// It is read for biometric sign-in only after the OS authenticates the user.
class BiometricLogin {
  BiometricLogin({LocalAuthentication? auth,FlutterSecureStorage? storage})
      : _auth=auth??LocalAuthentication(),_storage=storage??const FlutterSecureStorage(
        aOptions:AndroidOptions(encryptedSharedPreferences:true),
        iOptions:IOSOptions(accessibility:KeychainAccessibility.unlocked_this_device));
  static const key='lb_gastro_owner_biometric_session_v1';
  final LocalAuthentication _auth;
  final FlutterSecureStorage _storage;
  Future<bool> available()async{
    try{return await _auth.canCheckBiometrics&&(await _auth.getAvailableBiometrics()).isNotEmpty;}
    catch(_){return false;}
  }
  Future<bool> enrolled()async{
    try{return await _storage.containsKey(key:key);}catch(_){return false;}
  }
  Future<bool> authenticate()async{
    if(!await available())return false;
    try{return await _auth.authenticate(localizedReason:'Confirmá tu identidad para ingresar a LB Gastro',
      options:const AuthenticationOptions(biometricOnly:true,stickyAuth:true));}
    catch(_){return false;}
  }
  Future<RememberedSession?> read() async {
    final raw=await _storage.read(key:key);
    if(raw==null)return null;
    try{return RememberedSession.decode(raw);}
    catch(_){await clear();return null;}
  }
  Future<void> save(RememberedSession session)=>_storage.write(key:key,value:session.encode());
  Future<void> clear()=>_storage.delete(key:key);
}
