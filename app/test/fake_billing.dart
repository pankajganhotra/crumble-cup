import 'dart:async';

import 'package:crumblecup/purchases.dart';

class FakeBilling implements Billing {
  final _c = StreamController<List<Bought>>.broadcast();
  List<Bought>? inPlay = [];
  final started = <String>[], finished = <String>[];
  bool failFinish = false;
  void Function(Bought)? onFinish;
  void send(List<Bought> l) => _c.add(l);

  @override
  Stream<List<Bought>> get updates => _c.stream;
  @override
  Future<Map<String, String>> prices(Set<String> skus) async => {
    for (final s in skus)
      s: s.startsWith('cup')
          ? '₹89.00'
          : s == 'remove_ads'
          ? '₹149.00'
          : '₹99.00',
  };
  @override
  Future<List<Bought>?> owned() async => inPlay;
  @override
  Future<bool> buy(String sku) async {
    started.add(sku);
    return true;
  }

  @override
  Future<void> finish(Bought b) async {
    if (failFinish) throw StateError('offline');
    onFinish?.call(b);
    finished.add(b.sku);
  }
}
