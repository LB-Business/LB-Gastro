import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';

const apiBase=String.fromEnvironment('GASTRO_API',defaultValue:'https://api-gastro.lbcodeworks.com.ar');
class ApiFailure implements Exception {
  const ApiFailure(this.status,this.message);
  final int status;
  final String message;
  @override
  String toString()=>message;
}
class ReportReply {
  const ReportReply(this.data,this.etag);
  final Map<String,dynamic>? data;
  final String? etag;
}
class OwnerApi {
  Uri _uri(String path){
    final base=Uri.parse(apiBase);
    final debugLocal=kDebugMode&&base.scheme=='http'&&['localhost','127.0.0.1','10.0.2.2'].contains(base.host);
    if((base.scheme!='https'&&!debugLocal)||base.host.isEmpty||base.userInfo.isNotEmpty)throw const ApiFailure(0,'La API debe utilizar HTTPS.');
    return base.resolve(path);
  }
  Future<ReportReply> _request(String method,String path,{String? token,String? etag,Map<String,Object?>? payload})async{
    final client=HttpClient()..connectionTimeout=const Duration(seconds:8);
    try{
      final req=await client.openUrl(method,_uri(path)).timeout(const Duration(seconds:10));
      req.followRedirects=false;
      req.headers.set(HttpHeaders.acceptHeader,'application/json');
      if(token!=null)req.headers.set(HttpHeaders.authorizationHeader,'Bearer $token');
      if(etag!=null)req.headers.set(HttpHeaders.ifNoneMatchHeader,etag);
      if(payload!=null){req.headers.contentType=ContentType.json;req.write(jsonEncode(payload));}
      final res=await req.close().timeout(const Duration(seconds:15));
      final text=await utf8.decoder.bind(res).join().timeout(const Duration(seconds:15));
      if(res.statusCode==304)return ReportReply(null,res.headers.value(HttpHeaders.etagHeader));
      if(res.statusCode!=200){
        String message='No pudimos consultar el servidor. Intentá de nuevo.';
        try{message=(jsonDecode(text) as Map)['error']?.toString()??message;}catch(_){}
        throw ApiFailure(res.statusCode,message);
      }
      return ReportReply(jsonDecode(text) as Map<String,dynamic>,res.headers.value(HttpHeaders.etagHeader));
    }on ApiFailure{rethrow;}catch(_){throw const ApiFailure(0,'No hay conexión con LB Gastro. Revisá tu conexión.');}
    finally{client.close(force:true);}
  }
  Future<Map<String,dynamic>> loginDetails(String username,String password,{bool rememberBiometric=false}) async =>
    (await _request('POST','/v1/owner/login',payload:{'username':username,'password':password,if(rememberBiometric)'rememberBiometric':true})).data!;
  Future<String> login(String username,String password) async => (await loginDetails(username,password))['accessToken'] as String;
  Future<void> changePassword(String token,String currentPassword,String password) async {
    await _request('POST','/v1/owner/password',token:token,payload:{'currentPassword':currentPassword,'password':password});
  }
  Future<ReportReply> orders(String token,Map<String,String> filters,{String? cursor}) =>
    _request('GET','/v1/owner/orders?${Uri(queryParameters:{...filters,if(cursor!=null)'cursor':cursor}).query}',token:token);
  Future<ReportReply> report(String token,String period,String? etag,{String? anchor}){
    final query=Uri(queryParameters:{'period':period,'summaryOnly':'1',if(anchor!=null)'anchor':anchor}).query;
    return _request('GET','/v1/owner/report?$query',token:token,etag:etag);
  }
  Future<ReportReply> overview(String token,String? etag)=>
    _request('GET','/v1/owner/overview',token:token,etag:etag);
  Future<void> logout(String token) async {await _request('POST','/v1/owner/logout',token:token);}
}
