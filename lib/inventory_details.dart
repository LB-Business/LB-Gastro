part of 'main.dart';

IconData noticeIcon(Object? kind)=>switch(kind){
  'out_of_stock'=>Icons.remove_shopping_cart_outlined,
  'shift_opened'||'shift_closed'=>Icons.point_of_sale,
  'cash_difference'=>Icons.payments_outlined,
  'shift_overdue'=>Icons.schedule_outlined,
  'device_offline'=>Icons.cloud_off_outlined,
  'order_edited'=>Icons.edit_note,
  'order_voided'=>Icons.cancel_outlined,
  _=>Icons.inventory_2_outlined,
};

extension InventoryDetails on _OwnerHomeState {
  List<Widget> inventoryContent(Map<String,dynamic> d){
    final devices=rows(d['devices']);
    return [
      title('Stock disponible'),
      const SizedBox(height:4),
      subtitle('Existencias por caja · consulta de solo lectura'),
      const SizedBox(height:14),
      if(devices.isEmpty)panel(const Text('Todavía no hay cajas activas vinculadas.')),
      for(final device in devices)Padding(padding:const EdgeInsets.only(bottom:12),child:_inventoryDevice(device)),
    ];
  }
  Widget _inventoryDevice(Map<String,dynamic> device){
    final items=rows(device['items']);
    final stale=device['stale']!=false;
    final received=device['receivedAt']?.toString();
    final low=items.where((x)=>x['quantity'] is num&&((x['quantity'] as num)==0||(x['threshold'] is num&&(x['quantity'] as num)<=(x['threshold'] as num)))).length;
    final sorted=[...items]..sort((a,b){
      final c=(a['category']??'').toString().compareTo((b['category']??'').toString());
      return c!=0?c:a['name'].toString().compareTo(b['name'].toString());
    });
    return panel(Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Row(children:[
        Icon(stale?Icons.cloud_off_outlined:Icons.cloud_done_outlined,color:stale?red:teal,size:19),
        const SizedBox(width:8),
        Expanded(child:Text(devicesLabel(device),style:const TextStyle(fontWeight:FontWeight.w800,color:navy))),
      ]),
      const SizedBox(height:6),
      Text(received==null?'Sin actualización de inventario confirmada': 'Actualizado: ${localTime(received)}',style:TextStyle(fontSize:12,color:stale?red:muted)),
      if(stale)const Padding(padding:EdgeInsets.only(top:4),child:Text('Puede estar desactualizado.',style:TextStyle(color:red,fontSize:12))),
      if(low>0)Padding(padding:const EdgeInsets.only(top:8),child:Text('$low insumos o productos con stock bajo o agotado',style:const TextStyle(color:red,fontWeight:FontWeight.w700))),
      const Divider(height:24),
      if(sorted.isEmpty)const Text('No hay existencias informadas. Actualizá y sincronizá la caja.'),
      for(var i=0;i<sorted.length;i++)...[
        if(i==0||sorted[i]['category']!=sorted[i-1]['category'])Padding(padding:const EdgeInsets.only(top:8,bottom:5),child:Text((sorted[i]['category']??'Inventario').toString(),style:const TextStyle(color:muted,fontSize:12,fontWeight:FontWeight.w700))),
        _InventoryRow(sorted[i]),
        if(i!=sorted.length-1)const Divider(height:12),
      ],
    ]));
  }
  String devicesLabel(Map<String,dynamic> device)=>device['deviceId']?.toString()??'Caja';
}

class _InventoryRow extends StatelessWidget {
  const _InventoryRow(this.item);
  final Map<String,dynamic> item;
  @override Widget build(BuildContext context){
    final quantity=item['quantity'] as num?;
    final minimum=item['threshold'] as num?;
    final empty=quantity==0;
    final low=quantity!=null&&minimum!=null&&quantity<=minimum;
    final color=quantity==null?muted:empty||low?red:teal;
    return Row(children:[
      Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(item['name']?.toString()??'Producto',style:const TextStyle(fontWeight:FontWeight.w700)),
        if(empty||low)Text(empty?'Agotado':'Stock bajo',style:TextStyle(color:color,fontSize:12)),
      ])),
      const SizedBox(width:8),
      Text(quantity==null?'Sin cargar':'$quantity u.',style:TextStyle(color:color,fontWeight:FontWeight.w800)),
    ]);
  }
}
