import 'package:flutter_test/flutter_test.dart';
import 'package:lb_gastro_admin/main.dart';

void main(){
  test('cantidades se suman por categoría y nombre, nunca como importes',(){
    final result=summarizeShiftProducts([
      {'products':[{'name':'Pancho con piel','category':'Panchos','units':2},{'name':'Agua','category':'Bebidas','units':1}]},
      {'products':[{'name':'Pancho con piel','category':'Panchos','units':3},{'name':'Pancho veggie','category':'Panchos','units':1},{'name':'Helado','category':'Helados','units':4}]},
    ]);
    expect(result!.map((p)=>p['units']).toList(),[5,1,1,4]);
    expect(summarizeShiftProducts([{'products':[]},{'products':null}]),isNull);
    expect(summarizeShiftProducts([{'products':[]}]),isEmpty);
  });
}
