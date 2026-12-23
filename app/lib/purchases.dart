import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart' show PurchaseStateWrapper;
import 'package:in_app_purchase_android/in_app_purchase_android.dart';

import 'catalog.dart';
import 'save.dart';

enum BuyState { paid, pending, canceled, failed }

class Bought {
  const Bought(this.sku, this.state, {this.finish = false, this.raw});
  final String sku;
  final BuyState state;

  /// Play refunds a purchase that is not acknowledged within three days.
  final bool finish;
  final Object? raw;
}

/// The part of Google Play Billing the shop needs; faked in tests.
abstract class Billing {
  Stream<List<Bought>> get updates;
  Future<Map<String, String>> prices(Set<String> skus);

  /// Null when Play could not be asked, which must never look like "owns nothing".
  Future<List<Bought>?> owned();
  Future<bool> buy(String sku);
  Future<void> finish(Bought b);
}

class PlayBilling implements Billing {
  final _iap = InAppPurchase.instance;
  final _products = <String, ProductDetails>{};

  static Bought _of(PurchaseDetails d) => Bought(
    d.productID,
    switch (d.status) {
      PurchaseStatus.purchased || PurchaseStatus.restored => BuyState.paid,
      PurchaseStatus.pending => BuyState.pending,
      PurchaseStatus.canceled => BuyState.canceled,
      PurchaseStatus.error => BuyState.failed,
    },
    finish: d.pendingCompletePurchase,
    raw: d,
  );

  @override
  Stream<List<Bought>> get updates => _iap.purchaseStream.map((l) => [for (final d in l) _of(d)]);

  @override
  Future<Map<String, String>> prices(Set<String> skus) async {
    if (!await _iap.isAvailable()) return {};
    final r = await _iap.queryProductDetails(skus);
    for (final p in r.productDetails) {
      _products[p.id] = p;
    }
    return {for (final p in r.productDetails) p.id: p.price};
  }

  @override
  Future<List<Bought>?> owned() async {
    if (!await _iap.isAvailable()) return null;
    final r = await _iap.getPlatformAddition<InAppPurchaseAndroidPlatformAddition>().queryPastPurchases();
    if (r.error != null) return null;
    return [
      for (final d in r.pastPurchases)
        Bought(
          d.productID,
          d.billingClientPurchase.purchaseState == PurchaseStateWrapper.purchased ? BuyState.paid : BuyState.pending,
          finish: !d.billingClientPurchase.isAcknowledged,
          raw: d,
        ),
    ];
  }

  @override
  Future<bool> buy(String sku) async {
    final p = _products[sku];
    return p != null && await _iap.buyNonConsumable(purchaseParam: PurchaseParam(productDetails: p));
  }

  @override
  Future<void> finish(Bought b) => _iap.completePurchase(b.raw! as PurchaseDetails);
}

/// Shop state on top of [Billing]. An item is granted and saved first, then acknowledged,
/// so a crash in between is repaired by the next [sync].
/// shortcut: trusts Play on the device with no server receipt check, add one if fake purchases show up in the numbers.
class Purchases extends ChangeNotifier {
  Purchases(this._billing, this._save) {
    _sub = _billing?.updates.listen(_onUpdates, onError: (Object e) => _say('Google Play had a problem. You were not charged for anything new.'));
  }

  final Billing? _billing;
  final Save _save;
  StreamSubscription<List<Bought>>? _sub;

  Map<String, String> prices = {};
  final Set<String> pending = {};
  String? busy;
  String? message;

  void _say(String? m) {
    message = m;
    notifyListeners();
  }

  void clearMessage() => message = null;

  Future<void> start() async {
    await loadPrices();
    await sync();
  }

  Future<void> loadPrices() async {
    try {
      final p = await _billing?.prices(skus);
      if (p != null && p.isNotEmpty) prices = p;
    } catch (e) {
      debugPrint('Prices failed: $e');
    }
    notifyListeners();
  }

  /// Asks Play what this account owns. Runs at launch, on return to the app, and from Restore.
  Future<bool> sync() async {
    List<Bought>? list;
    try {
      list = await _billing?.owned();
    } catch (e) {
      debugPrint('Owned query failed: $e');
    }
    if (list == null) return false;
    pending
      ..clear()
      ..addAll([
        for (final b in list)
          if (b.state == BuyState.pending) b.sku,
      ]);
    final paid = [
      for (final b in list)
        if (b.state == BuyState.paid) b,
    ];
    await _save.syncPaid({for (final b in paid) b.sku});
    await _acknowledge(paid);
    notifyListeners();
    return true;
  }

  Future<void> restore() async {
    final before = _save.ownedCount;
    if (!await sync()) return _say('Could not reach Google Play. Check your connection and try again.');
    final n = _save.ownedCount - before;
    _say(n > 0 ? 'Restored $n ${n == 1 ? 'item' : 'items'}.' : 'Everything you bought is already here.');
  }

  Future<void> buy(String sku) async {
    if (busy != null || pending.contains(sku)) return;
    if (!prices.containsKey(sku)) return _say('This is not available from Google Play right now.');
    busy = sku;
    _say(null);
    try {
      if (!await _billing!.buy(sku)) {
        busy = null;
        _say('Google Play could not start the purchase.');
      }
    } catch (e) {
      debugPrint('Buy failed: $e');
      busy = null;
      // The usual cause is an item this account already owns.
      await sync();
      _say('Google Play could not start the purchase.');
    }
  }

  Future<void> _onUpdates(List<Bought> list) async {
    for (final b in list) {
      if (b.sku == busy || b.sku.isEmpty) busy = null;
      if (b.sku.isEmpty && b.state == BuyState.paid) {
        await sync(); // Play reported success without naming the item
        continue;
      }
      switch (b.state) {
        case BuyState.paid:
          pending.remove(b.sku);
          await _save.grantPaid(b.sku);
          final item = catalog.where((i) => i.sku == b.sku).firstOrNull;
          if (item != null) await _save.equip(item);
          _say(b.sku == removeAds ? 'Ads are off. Thank you.' : 'It is yours, and it is on the counter.');
        case BuyState.pending:
          pending.add(b.sku);
          _say('Payment is waiting for approval. The item unlocks when Google Play confirms it.');
        case BuyState.canceled:
          pending.remove(b.sku);
          busy = null;
          _say(null);
        case BuyState.failed:
          pending.remove(b.sku);
          busy = null;
          _say('The purchase did not go through.');
          await sync(); // covers "already owned"
      }
    }
    await _acknowledge([
      for (final b in list)
        if (b.state == BuyState.paid) b,
    ]);
    if (list.isEmpty) busy = null;
    notifyListeners();
  }

  Future<void> _acknowledge(Iterable<Bought> list) async {
    for (final b in list.where((b) => b.finish)) {
      try {
        await _billing!.finish(b);
      } catch (e) {
        debugPrint('Acknowledge failed, next sync retries: $e');
      }
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
