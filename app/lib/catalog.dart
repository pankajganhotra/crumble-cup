enum Kind { cup, sweets, room }

/// Everything in the shop is cosmetic. An item is free, costs coins, or is sold on Google Play ([sku]).
class Item {
  const Item(this.id, this.kind, this.name, this.line, {this.coins = 0, this.sku});
  final String id, name, line;
  final Kind kind;
  final int coins;
  final String? sku;
  bool get free => coins == 0 && sku == null;
}

const removeAds = 'remove_ads';

const catalog = <Item>[
  Item('cobalt', Kind.cup, 'Cobalt', 'Deep blue glaze with a gilt rim'),
  Item('kulhad', Kind.cup, 'Kulhad', 'Unglazed clay, straight off the wheel', coins: 250),
  Item('jade', Kind.cup, 'Jade crackle', 'Pale green glaze with fine crackle lines', coins: 700),
  Item('glass', Kind.cup, 'Cutting glass', 'The ribbed tea-stall glass, filled to the line', sku: 'cup_glass'),
  Item('chintz', Kind.cup, 'Chintz', 'White porcelain with printed garden flowers', sku: 'cup_chintz'),
  Item('copper', Kind.cup, 'Hammered copper', 'Beaten copper with a brass handle', sku: 'cup_copper'),
  Item('cookies', Kind.sweets, 'Cookies', 'Six from the house oven'),
  Item('macarons', Kind.sweets, 'Macarons', 'Rose, pistachio, lemon, cocoa and berry', coins: 500),
  Item('doughnuts', Kind.sweets, 'Doughnuts', 'Glazed, drizzled and sprinkled', sku: 'set_doughnuts'),
  Item('mithai', Kind.sweets, 'Mithai', 'Ladoo, gulab jamun, kaju katli, barfi, jalebi', sku: 'set_mithai'),
  Item('cafe', Kind.room, 'Green café', 'Morning light by the pastry case'),
  Item('sea', Kind.room, 'Sea window', 'The sun going down over the water', coins: 400),
  Item('snow', Kind.room, 'Snow day', 'Bare trees and a warm counter', coins: 900),
  Item('garden', Kind.room, 'Pond garden', 'A pavilion across the water', sku: 'room_garden'),
  Item('city', Kind.room, 'City lights', 'The skyline after dark', sku: 'room_city'),
];

final Map<String, Item> byId = {for (final i in catalog) i.id: i};
final Set<String> skus = {removeAds, for (final i in catalog) ?i.sku};
Item defaultOf(Kind k) => catalog.firstWhere((i) => i.kind == k);

/// Sprite names in a set: five regulars, then the gold one.
const sweetsArt = <String, List<String>>{
  'cookies': ['choc', 'linzer', 'velvet', 'pistachio', 'hazelnut', 'gold'],
  'macarons': ['mac_rose', 'mac_pista', 'mac_lemon', 'mac_cocoa', 'mac_berry', 'mac_gold'],
  'doughnuts': ['don_pink', 'don_choc', 'don_blue', 'don_matcha', 'don_mango', 'don_gold'],
  'mithai': ['mit_ladoo', 'mit_gulab', 'mit_katli', 'mit_barfi', 'mit_jalebi', 'mit_gold'],
};

/// Avatars are pictures already in the app, so none of them is locked.
const avatars = ['linzer', 'choc', 'pistachio', 'mac_rose', 'mac_berry', 'don_pink', 'don_blue', 'mit_ladoo', 'mit_jalebi'];
