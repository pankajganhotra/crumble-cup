# Crumble Cup

Slide the cup with your thumb and catch the falling sweets. Three misses end the run.

- `/` is the web version (one HTML file) and the privacy policy, live at https://crumble-cup.vercel.app
- `app/` is the Android game in Flutter: `in.co.thevibecoder.crumblecup`

## App

| File | What it holds |
|---|---|
| `lib/rules.dart` | the whole game: physics, scoring, difficulty. No Flutter, fully tested |
| `lib/catalog.dart` | every cup, sweet set and room, with its coin price or Google Play product id |
| `lib/save.dart` | profile, wallet and settings, on the phone only |
| `lib/purchases.dart` | Google Play purchases: buy, pending, cancelled, restore, refunds |
| `lib/ads.dart` | consent, rewarded ads, and the capped ad between runs |

`flutter test` covers scoring, wallet and purchases. `flutter build web -t tool/shots.dart` makes a preview with stand-in prices.

**Before production:** replace Google's test ad ids in `lib/ads.dart` and `AndroidManifest.xml` with the real AdMob ids.

Release: push a `v*` tag, or run the Release workflow and pick a track.
