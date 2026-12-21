part of 'main.dart';

const _shiftAmountKeys = [
  'cashCents', 'cardCents', 'transferCents', 'paidCount', 'voidedCount',
];

DateTime _shiftLocal(num ms) =>
    DateTime.fromMillisecondsSinceEpoch(ms.toInt(), isUtc: true)
        .subtract(const Duration(hours: 3));
String _shiftTime(num ms) {
  final d = _shiftLocal(ms);
  return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

num _shiftExpected(Map<String, dynamic> shift) =>
    value(shift, 'openingCents') + value(shift, 'cashCents') +
    value(shift, 'cashInCents') - value(shift, 'cashOutCents');

num _shiftRevenue(Map<String, dynamic> shift) =>
    value(shift, 'cashCents') + value(shift, 'cardCents') + value(shift, 'transferCents');

bool _shiftClosed(Map<String, dynamic> shift) =>
    shift['closedAt'] != null && shift['countedCents'] is num;

/// Only aggregate when all shifts have reconciled product detail from the API.
List<Map<String,dynamic>>? summarizeShiftProducts(Iterable<Map<String,dynamic>> shifts){
  final totals=<String,Map<String,dynamic>>{};
  for(final shift in shifts){
    final products=shift['products'];
    if(products is! List)return null;
    for(final raw in products){
      if(raw is! Map<String,dynamic>)return null;
      final name=raw['name'],category=raw['category'],units=raw['units'];
      if(name is! String||category is! String||units is! int||units<1)return null;
      // Delimiter cannot collide with either name or category, even if a
      // business uses unusual characters in product names.
      final key='${category.length}:$category$name';
      final p=totals.putIfAbsent(key,()=>{'category':category,'name':name,'units':0});
      p['units']=value(p,'units')+units;
    }
  }
  final result=totals.values.toList();
  int rank(String s)=>const {'Panchos':0,'Bebidas':1,'Helados':2}[s]??3;
  result.sort((a,b){
    final ac=a['category'] as String,bc=b['category'] as String;
    final r=rank(ac).compareTo(rank(bc));
    if(r!=0)return r;
    final c=ac.compareTo(bc);
    return c==0?(a['name'] as String).compareTo(b['name'] as String):c;
  });
  return result;
}
Widget shiftProductUnits(List<Map<String,dynamic>>? products){
  return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    const Divider(color:line),
    const Text('Unidades vendidas',style:TextStyle(color:navy,fontWeight:FontWeight.w800)),
    const SizedBox(height:4),
    if(products==null)
      const Text('Pendiente de conciliar el detalle de ventas del turno. Actualizá cuando la caja termine de sincronizar.',style:TextStyle(color:muted,fontSize:12))
    else if(products.isEmpty)
      const Text('Sin productos vendidos.',style:TextStyle(color:muted,fontSize:12))
    else
      for(final category in products.map((p)=>p['category'] as String).toSet()) ...[
        Padding(padding:const EdgeInsets.only(top:7,bottom:4),child:Row(children:[
          Expanded(child:Text(category.isEmpty?'Otros':category,style:const TextStyle(color:teal,fontWeight:FontWeight.w800))),
          Text('${products.where((p)=>p['category']==category).fold<num>(0,(sum,p)=>sum+value(p,'units'))} u.',style:const TextStyle(color:teal,fontWeight:FontWeight.w800)),
        ])),
        for(final product in products.where((p)=>p['category']==category))
          Padding(padding:const EdgeInsets.only(left:7,bottom:3),child:Row(children:[
            Expanded(child:Text(product['name'] as String,style:const TextStyle(fontSize:13))),
            Text('${value(product,'units')} u.',style:const TextStyle(fontWeight:FontWeight.w700,fontSize:13)),
          ])),
      ],
  ]);
}

/// Group actual synchronized cash sessions by configurable label AND schedule.
/// Opening funds and cash movements never count as revenue.
List<Map<String, dynamic>> summarizeSalesShifts(Iterable<Map<String, dynamic>> shifts) {
  final groups = <String, Map<String, dynamic>>{};
  for (final shift in shifts) {
    final start = shift['windowStart'], end = shift['windowEnd'];
    if (start is! num || end is! num || end <= start) {
      throw const FormatException('Turno sin horario válido');
    }
    final name = shift['name']?.toString() ?? 'Turno';
    final startTime = _shiftTime(start), endTime = _shiftTime(end);
    final key = '$name|$startTime|$endTime|${end - start}';
    final group = groups.putIfAbsent(key, () => <String, dynamic>{
      'name': name, 'schedule': '$startTime–$endTime',
      'startTime': startTime, 'sessions': <Map<String, dynamic>>[],
      'closedCount': 0, 'openCount': 0, 'shortageCents': 0, 'surplusCents': 0,
      for (final k in _shiftAmountKeys) k: 0,
    });
    (group['sessions'] as List<Map<String, dynamic>>).add(shift);
    for (final k in _shiftAmountKeys) {
      group[k] = value(group, k) + value(shift, k);
    }
    if (_shiftClosed(shift)) {
      group['closedCount'] = value(group, 'closedCount') + 1;
      final difference = value(shift, 'countedCents') - _shiftExpected(shift);
      if (difference < 0) {
        group['shortageCents'] = value(group, 'shortageCents') - difference;
      } else {
        group['surplusCents'] = value(group, 'surplusCents') + difference;
      }
    } else {
      group['openCount'] = value(group, 'openCount') + 1;
    }
  }
  for(final group in groups.values){
    group['products']=summarizeShiftProducts(rows(group['sessions']));
  }
  return groups.values.toList()..sort((a, b) {
    final time = a['startTime'].toString().compareTo(b['startTime'].toString());
    return time != 0 ? time : a['name'].toString().compareTo(b['name'].toString());
  });
}

class SalesShiftBreakdown extends StatefulWidget {
  const SalesShiftBreakdown({super.key, required this.api, required this.token,
    required this.from, required this.to, required this.onExpired});
  final OwnerApi api;
  final String token, from, to;
  final VoidCallback onExpired;
  @override
  State<SalesShiftBreakdown> createState() => _SalesShiftBreakdownState();
}

class _SalesShiftBreakdownState extends State<SalesShiftBreakdown>
    with AutomaticKeepAliveClientMixin {
  List<Map<String, dynamic>>? groups;
  bool loading = false;
  String? error;
  int generation = 0;
  int completed = 0, totalDays = 0;
  DateTime? checked;
  @override
  bool get wantKeepAlive => true;
  @override
  void initState() {
    super.initState();
    load();
  }
  @override
  void didUpdateWidget(covariant SalesShiftBreakdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.from != widget.from || oldWidget.to != widget.to ||
        oldWidget.token != widget.token || oldWidget.api != widget.api) {
      groups = null;
      checked = null;
      load();
    }
  }
  @override
  void dispose() {
    generation++;
    super.dispose();
  }
  Future<void> load() async {
    final id = ++generation;
    final api = widget.api, token = widget.token;
    bool active() => mounted && id == generation;
    setState(() {
      loading = true;
      error = null;
      completed = 0;
      totalDays = 0;
    });
    try {
      final begin = DateTime.parse('${widget.from}T00:00:00Z');
      final end = DateTime.parse('${widget.to}T00:00:00Z');
      final count = end.difference(begin).inDays + 1;
      if (count < 1 || count > 31) {
        throw const FormatException('Período de turnos inválido.');
      }
      setState(() => totalDays = count);
      // Reuse the existing daily API, with at most four requests in flight.
      // Do not silently show partial totals if even one day fails.
      final all = <Map<String, dynamic>>[];
      for (var i = 0; i < count; i += 4) {
        if (!active()) return;
        final batch = await Future.wait([
          for (var j = i; j < count && j < i + 4; j++)
            api.cashShifts(token, dayKey(begin.add(Duration(days: j)))),
        ]);
        if (!active()) return;
        for (final day in batch) {
          if (day['truncated'] == true) {
            throw const ApiFailure(0, 'Hay demasiados turnos en un día. El resumen no se puede calcular completo.');
          }
          if (day['items'] is! List) {
            throw const FormatException('Respuesta de turnos incompleta.');
          }
          all.addAll(rows(day['items']));
        }
        setState(() => completed += batch.length);
      }
      final result = summarizeSalesShifts(all);
      if (active()) setState(() {
        groups = result;
        checked = DateTime.now();
      });
    } on ApiFailure catch (e) {
      if (!active()) return;
      if (e.status == 401) {
        widget.onExpired();
        return;
      }
      setState(() => error = e.status == 404
          ? 'El servidor todavía no permite consultar los turnos.'
          : e.message);
    } catch (_) {
      if (active()) setState(() => error = 'No se pudo consultar el período completo.');
    } finally {
      if (active()) setState(() => loading = false);
    }
  }

  Widget amount(String label, num n, {Color color = ink}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(children: [
      Expanded(child: Text(label, style: const TextStyle(color: muted, fontSize: 13))),
      Flexible(child: Text(money(n), textAlign: TextAlign.end,
          style: TextStyle(color: color, fontWeight: FontWeight.w700))),
    ]),
  );

  void showSessions(Map<String, dynamic> group) {
    final sessions = List<Map<String, dynamic>>.of(rows(group['sessions']))
      ..sort((a, b) => value(b, 'windowStart').compareTo(value(a, 'windowStart')));
    showModalBottomSheet<void>(context: context, isScrollControlled: true,
      showDragHandle: true, builder: (context) => SafeArea(
        child: SizedBox(height: MediaQuery.sizeOf(context).height * .78,
          child: Column(children: [
            Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text('${group['name']} · ${group['schedule']}',
                style: const TextStyle(color: navy, fontSize: 20, fontWeight: FontWeight.w900))),
            Expanded(child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              itemCount: sessions.length,
              separatorBuilder: (context, index) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final s = sessions[i], closed = _shiftClosed(sessions[i]);
                final diff = closed ? value(s, 'countedCents') - _shiftExpected(s) : 0;
                return Container(padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: Colors.white,
                    border: Border.all(color: line), borderRadius: BorderRadius.circular(14)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(dateLabel(dayKey(_shiftLocal(value(s, 'windowStart')))),
                      style: const TextStyle(fontWeight: FontWeight.w800, color: navy)),
                    Text('${s['responsible'] ?? 'Caja'} · ${s['deviceId'] ?? ''}',
                      style: const TextStyle(color: muted, fontSize: 12)),
                    Text(closed ? 'Cerrado' : 'Sin cierre', style: TextStyle(color: closed ? teal : muted)),
                    const Divider(color: line),
                    amount('Ventas', _shiftRevenue(s)),
                    amount('Efectivo', value(s, 'cashCents')),
                    amount('Tarjeta', value(s, 'cardCents')),
                    amount('Transferencia / QR', value(s, 'transferCents')),
                    amount('Fondo inicial', value(s, 'openingCents')),
                    amount('Ingresos de caja', value(s, 'cashInCents')),
                    amount('Retiros de caja', value(s, 'cashOutCents')),
                    amount('Efectivo esperado', _shiftExpected(s)),
                    if (closed) ...[
                      amount('Efectivo contado', value(s, 'countedCents')),
                      amount(diff < 0 ? 'Faltante de caja' : diff > 0 ? 'Sobrante de caja' : 'Caja cuadrada',
                        diff.abs(), color: diff < 0 ? red : diff > 0 ? const Color(0xff986416) : teal),
                      if ((s['closingNote'] ?? '').toString().trim().isNotEmpty)
                        Text('Observación: ${s['closingNote']}', style: const TextStyle(color: muted)),
                    ] else const Text('Arqueo pendiente.', style: TextStyle(color: muted)),
                    shiftProductUnits(summarizeShiftProducts([s])),
                  ]));
              },
            )),
          ]),
        ),
      ));
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final data = groups;
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22),
        border: Border.all(color: line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.schedule_outlined, color: teal, size: 24),
          const SizedBox(width: 8),
          const Expanded(child: Text('Ventas por turnos',
              style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: navy))),
          IconButton(tooltip: 'Actualizar turnos', onPressed: loading ? null : load,
            icon: const Icon(Icons.refresh, color: teal)),
        ]),
        const Text('Según el día de inicio de cada turno. Un turno nocturno puede incluir ventas del día siguiente.',
          style: TextStyle(color: muted, fontSize: 12)),
        if (loading) ...[
          const SizedBox(height: 10),
          LinearProgressIndicator(value: totalDays == 0 ? null : completed / totalDays, color: teal),
          Text('Consultando turnos: $completed de $totalDays días',
            style: const TextStyle(color: muted, fontSize: 12)),
        ],
        if (error != null) ...[
          const SizedBox(height: 8),
          Text(error!, style: const TextStyle(color: red)),
          if (data != null) const Text('Se muestra la última consulta completa.', style: TextStyle(color: muted)),
          TextButton(onPressed: loading ? null : load, child: const Text('Reintentar turnos')),
        ],
        if (checked != null)
          Text('Actualizado: ${checked!.hour.toString().padLeft(2, '0')}:${checked!.minute.toString().padLeft(2, '0')}',
            style: const TextStyle(color: muted, fontSize: 11)),
        if (data != null) ...[
          const Divider(color: line),
          if (data.isEmpty) const Text('No hay turnos sincronizados en este período.',
              style: TextStyle(color: muted)),
          if (data.isNotEmpty) ...[
            const Text('Total de turnos sincronizados', style: TextStyle(color: muted, fontSize: 12)),
            Text(money(data.fold<num>(0, (sum, s) => sum + _shiftRevenue(s))),
                style: const TextStyle(fontSize: 28, color: navy, fontWeight: FontWeight.w900)),
            const SizedBox(height: 12),
            for (final group in data) ...[
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(color: paper, borderRadius: BorderRadius.circular(14)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text('${group['name']} · ${group['schedule']}',
                      style: const TextStyle(color: navy, fontWeight: FontWeight.w800))),
                    TextButton(onPressed: () => showSessions(group), child: const Text('Ver detalle')),
                  ]),
                  Text(money(_shiftRevenue(group)), style: const TextStyle(fontSize: 25,
                    color: navy, fontWeight: FontWeight.w900)),
                  Text('${value(group, 'paidCount')} pedidos · ${value(group, 'voidedCount')} anulados',
                    style: const TextStyle(color: muted, fontSize: 12)),
                  Text('${value(group, 'closedCount')} cerrados · ${value(group, 'openCount')} sin cierre',
                    style: const TextStyle(color: muted, fontSize: 12)),
                  const Divider(color: line),
                  amount('Efectivo', value(group, 'cashCents')),
                  amount('Tarjeta', value(group, 'cardCents')),
                  amount('Transferencia / QR', value(group, 'transferCents')),
                  if (value(group, 'closedCount') > 0) ...[
                    const Divider(color: line),
                    amount('Faltantes en cierres', value(group, 'shortageCents'), color: red),
                    amount('Sobrantes en cierres', value(group, 'surplusCents'), color: const Color(0xff986416)),
                  ],
                  shiftProductUnits(group['products'] as List<Map<String,dynamic>>?),
                ]),
              ),
              const SizedBox(height: 8),
            ],
            const Text('Los importes y unidades corresponden a los resúmenes conciliados de caja. Pueden diferir de las ventas por fecha debido a turnos nocturnos, ventas sin turno, anulaciones posteriores al cierre o sincronización pendiente.',
              style: TextStyle(color: muted, fontSize: 12)),
          ],
        ],
      ]),
    );
  }
}

class OwnerSaleTicket extends StatelessWidget {
  const OwnerSaleTicket({super.key, required this.business, required this.order});
  final String business;
  final Map<String, dynamic> order;
  static const _mono = TextStyle(fontFamily: 'monospace', color: Color(0xff232323), fontSize: 14);
  String get _number => (order['number'] ?? '—').toString().padLeft(3, '0');
  Widget _center(String text, {double size = 14, bool bold = false}) => Text(
    text, textAlign: TextAlign.center,
    style: _mono.copyWith(fontSize: size, fontWeight: bold ? FontWeight.w900 : FontWeight.w400),
  );
  Widget _amount(String label, num amount, {bool strong = false}) => Row(children: [
    Expanded(child: Text(label, style: _mono.copyWith(fontWeight: strong ? FontWeight.w900 : FontWeight.w400))),
    Flexible(child: Text(money(amount), textAlign: TextAlign.end,
      style: _mono.copyWith(fontSize: strong ? 21 : 14, fontWeight: strong ? FontWeight.w900 : FontWeight.w400))),
  ]);
  Widget _rule() => Padding(padding: const EdgeInsets.symmetric(vertical: 10),
    child: LayoutBuilder(builder: (_, c) => Text(List.filled((c.maxWidth / 8).floor().clamp(1, 80).toInt(), '-').join(),
      maxLines: 1, overflow: TextOverflow.clip, style: _mono.copyWith(color: muted))));

  @override
  Widget build(BuildContext context) {
    final items = rows(order['lines']);
    final cancelled = order['status'] == 'voided';
    final timestamp = order['createdAt']?.toString();
    final parsed = DateTime.tryParse(timestamp ?? '')?.toUtc().subtract(const Duration(hours: 3));
    final date = parsed == null ? (order['day']?.toString() ?? 'Fecha no disponible') :
      '${dateLabel(dayKey(parsed))}  ${parsed.hour.toString().padLeft(2, '0')}:${parsed.minute.toString().padLeft(2, '0')}';
    return SafeArea(child: SizedBox(
      height: MediaQuery.sizeOf(context).height * .78,
      child: ListView(padding: const EdgeInsets.fromLTRB(18, 0, 18, 24), children: [
        Row(children: [
          const Expanded(child: Text('Ticket del pedido', style: TextStyle(fontSize: 19, color: navy, fontWeight: FontWeight.w800))),
          IconButton(tooltip: 'Cerrar ticket', onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close)),
        ]),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
          decoration: BoxDecoration(color: Colors.white, border: Border.all(color: line),
            boxShadow: const [BoxShadow(color: Color(0x10000000), blurRadius: 10, offset: Offset(0, 4))]),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _center(business.toUpperCase(), size: 22, bold: true),
            _center('TICKET INTERNO'),
            const SizedBox(height: 8),
            _center('PEDIDO $_number', size: 25, bold: true),
            _center(date),
            if (cancelled) ...[
              const SizedBox(height: 8),
              const Text('ANULADO', textAlign: TextAlign.center, style: TextStyle(color: red, fontSize: 20, fontWeight: FontWeight.w900)),
              if ((order['voidReason'] ?? '').toString().trim().isNotEmpty)
                Text('Motivo: ${order['voidReason']}', style: _mono.copyWith(color: red)),
            ],
            _rule(),
            if (items.isEmpty) const Text('Detalle de productos no disponible.', style: _mono),
            for (final l in items) ...[
              Text('${l['quantity']} × ${l['name']}', style: _mono.copyWith(fontWeight: FontWeight.w800)),
              if ((l['notes'] ?? '').toString().trim().isNotEmpty)
                Padding(padding: const EdgeInsets.only(left: 14, top: 3),
                  child: Text('› ${l['notes']}', style: _mono)),
              const SizedBox(height: 4),
              _amount('${money(value(l, 'unitPriceCents'))} c/u', value(l, 'totalCents')),
              const SizedBox(height: 12),
            ],
            _rule(),
            _amount(cancelled ? 'TOTAL ORIGINAL' : 'TOTAL', value(order, 'totalCents'), strong: true),
            const SizedBox(height: 6),
            Text('Pago: ${order['payment'] ?? 'No registrado'}', style: _mono),
            if ((order['createdBy'] ?? '').toString().trim().isNotEmpty)
              Text('Caja: ${order['createdBy']}', style: _mono),
            if (value(order, 'revision') > 2)
              Text('Revisión: ${order['revision']}', style: _mono),
            const SizedBox(height: 18),
            _center('NO VÁLIDO COMO FACTURA', bold: true),
          ]),
        ),
        const SizedBox(height: 12),
        const Text('Copia digital del pedido sincronizado.', textAlign: TextAlign.center,
          style: TextStyle(color: muted, fontSize: 12)),
      ]),
    ));
  }
}
