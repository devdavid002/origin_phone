# OriginOS – iOS-style phone for FiveM (ESX)

![OriginOS](docs/preview.jpg)

**Ingyenes, nyílt forráskódú, iOS 18 stílusú telefon ESX Legacy szerverekhez.**
**Free, open-source, iOS 18 style smartphone for ESX Legacy servers.**

Made by **Origin Shop (FIVEM READY SCRIPT)** · License: MIT · [Discord](https://discord.gg/GVmRFkWT42)

[Magyar](#magyar) · [English](#english)

---

## Magyar

### Funkciók

- **iOS 18 dizájn:** dynamic island, zárolási képernyő, widgetek, sötét és világos mód, 6 háttérkép
- **Értesítések:** sáv a telefonon, kicsúszó telefon zárt állapotban, értesítési központ, jelvények az ikonokon
- **Hangok:** 6 csengőhang és 5 értesítési hang (saját, szabadon használható), hangerő, néma mód, „Ne zavarjanak”, tárcsázó hangok, kicsengés
- **A közelben lévők is hallják a csengést**, távolsággal halkulva
- **Vezérlőközpont:** néma, fókusz, világos mód, streamer mód, fényerő, hangerő, gyorsgombok
- **Hívások:** iOS-hívásképernyő, kicsinyíthető hívás az islandben, pma-voice hívócsatorna, híváselőzmények
- **Üzenetek:** privát és csoportos chat, kép, GPS-helyzet és névjegy küldése
- **Bank:** egyenleg, átutalás telefonszámra (offline játékosnak is), tranzakciók
- **Csipogó** (közösségi app), **Mail**, **Hirdetések**, **Segélyhívás + Diszpécser**, **Ügyfélkapu**, **Garázs**, **Futár munka**, **Jegyzetek**, **Számológép**
- **Kamera és galéria beépített képmentéssel** – nem kell hozzá screenshot-basic
- **Jelkód**, streamer mód, egyedi telefonszám minden telefon tárgyhoz
- **Teszt mód** adminoknak, hogy egyedül is mindent kipróbálhass

### Követelmények

- [es_extended](https://github.com/esx-framework/esx_core) (ESX Legacy)
- [oxmysql](https://github.com/overextended/oxmysql)
- Ajánlott: [pma-voice](https://github.com/AvarianKnight/pma-voice) (hang a hívásokhoz)
- Opcionális: ox_inventory vagy origin_inventory (minden telefon tárgynak saját száma lesz)

### Telepítés

1. Másold az `origin_phone` mappát a `resources` mappába.
2. Írd a `server.cfg`-be az ESX és az oxmysql után:
   ```
   ensure origin_phone
   ```
3. Hozd létre a `phone` tárgyat (ha `Config.RequireItem = 'phone'`):
   - **ESX:** `INSERT INTO items (name, label, weight) VALUES ('phone', 'Telefon', 1);`
   - **ox_inventory** (`data/items.lua`):
     ```lua
     ['phone'] = { label = 'Telefon', weight = 190, stack = false, close = true, client = { export = 'origin_phone.useItem' } },
     ```
   - Tárgy nélkül: `Config.RequireItem = false`
4. Indítsd újra a szervert. Az adatbázis táblákat a script magától létrehozza.

### Fotók

Alapból a telefon saját képmentőt használ (`Config.Upload = 'builtin'`), a képek a `photos` mappába kerülnek. A képek címét a szerver a `web_baseUrl` alapján magától megtalálja. Ha nem, add meg kézzel:

```
set origin_phone_url "http://SZERVER_IP:30120/origin_phone/photos"
```

További lehetőségek: `'server'` (screenshot-basic, szerveren mentve) vagy `'discord'` (screenshot-basic + `set origin_phone_webhook "..."`). A `'discord'` módban a webhook eljut a kliensekhez, ezért nem ajánlott.

### Fontosabb beállítások (`config.lua`)

| Beállítás | Leírás |
|---|---|
| `Config.OpenKey` | Megnyitó billentyű (alap: F1) |
| `Config.RequireItem` | Szükséges tárgy neve, vagy `false` |
| `Config.Inventory` | `'auto'`, `'ox'`, `'origin'`, `'esx'` |
| `Config.RingDistance` | Ennyi méterre hallják mások a csengést (0 = ki) |
| `Config.LockScreen` | Zárolási képernyő alapból |
| `Config.CityName`, `Config.OSName`, `Config.Carrier` | Feliratok a telefonon |
| `Config.Ringtones`, `Config.NotifSounds`, `Config.Wallpapers` | Hangok és háttérképek |
| `Config.Services` | Segélyhívó szolgálatok és munkák |
| `Config.Ads`, `Config.Social`, `Config.Mail`, `Config.Courier` | Az appok beállításai |

### Teszt mód

`Config.TestMode = true` esetén adminoknak elérhető a `/telteszt` parancs:

`uzenet` · `hivas` · `nemfogadott` · `ertesites` · `csenges`

A teszt szám (`5550000`) felveszi a hívást, és válaszol az üzenetekre. Éles szerveren kapcsold ki.

### Exportok

```lua
exports.origin_phone:GetNumber(source)
exports.origin_phone:GetSource(number)
exports.origin_phone:IsInCall(source)
exports.origin_phone:SendMessage(fromNumber, toNumber, text)
exports.origin_phone:Notify(source, title, text, app)

exports.origin_phone:IsOpen()
exports.origin_phone:Open(app)
exports.origin_phone:Close()
```

---

## English

### Features

- **iOS 18 design:** dynamic island, lock screen, widgets, dark and light mode, 6 wallpapers
- **Notifications:** in-phone banners, the phone peeks up when closed, notification center, app badges
- **Sounds:** 6 ringtones and 5 notification sounds (original, free to use), volume, silent mode, Do Not Disturb, dial tones, ringback
- **Nearby players hear your ringtone**, fading with distance
- **Control center:** silent, focus, light mode, streamer mode, brightness, volume, shortcuts
- **Calls:** iOS call screen, minimised call in the dynamic island, pma-voice call channels, call history
- **Messages:** private and group chats, photos, GPS location and contact sharing
- **Bank:** balance, transfers to phone numbers (offline players too), transactions
- **Social app**, **Mail**, **Ads**, **Emergency calls + Dispatch**, **Gov portal**, **Garage**, **Courier job**, **Notes**, **Calculator**
- **Camera and gallery with built-in screenshots** – no screenshot-basic needed
- **Passcode**, streamer mode, unique number for every phone item
- **Test mode** for admins, so you can test everything alone

### Requirements

- [es_extended](https://github.com/esx-framework/esx_core) (ESX Legacy)
- [oxmysql](https://github.com/overextended/oxmysql)
- Recommended: [pma-voice](https://github.com/AvarianKnight/pma-voice) (voice in calls)
- Optional: ox_inventory or origin_inventory (every phone item gets its own number)

### Installation

1. Copy the `origin_phone` folder into `resources`.
2. Add to `server.cfg` after ESX and oxmysql:
   ```
   ensure origin_phone
   ```
3. Create the `phone` item (if `Config.RequireItem = 'phone'`):
   - **ESX:** `INSERT INTO items (name, label, weight) VALUES ('phone', 'Phone', 1);`
   - **ox_inventory** (`data/items.lua`):
     ```lua
     ['phone'] = { label = 'Phone', weight = 190, stack = false, close = true, client = { export = 'origin_phone.useItem' } },
     ```
   - No item: `Config.RequireItem = false`
4. Restart the server. Database tables are created automatically.

### Photos

By default the phone uses its own screenshot system (`Config.Upload = 'builtin'`) and saves photos to the `photos` folder. The image URL is detected from `web_baseUrl`. If that fails, set it manually:

```
set origin_phone_url "http://SERVER_IP:30120/origin_phone/photos"
```

Other options: `'server'` (screenshot-basic, saved on the server) or `'discord'` (screenshot-basic + `set origin_phone_webhook "..."`). In `'discord'` mode the webhook is sent to clients, so it is not recommended.

### Main settings (`config.lua`)

| Setting | Description |
|---|---|
| `Config.OpenKey` | Open key (default: F1) |
| `Config.RequireItem` | Required item name, or `false` |
| `Config.Inventory` | `'auto'`, `'ox'`, `'origin'`, `'esx'` |
| `Config.RingDistance` | Distance in metres at which others hear the ringtone (0 = off) |
| `Config.LockScreen` | Lock screen by default |
| `Config.CityName`, `Config.OSName`, `Config.Carrier` | Labels on the phone |
| `Config.Ringtones`, `Config.NotifSounds`, `Config.Wallpapers` | Sounds and wallpapers |
| `Config.Services` | Emergency services and their jobs |
| `Config.Ads`, `Config.Social`, `Config.Mail`, `Config.Courier` | App settings |

The interface language is Hungarian. Labels live in `html/app.js` and `config.lua` if you want to translate them.

### Test mode

With `Config.TestMode = true`, admins can use `/telteszt`:

`uzenet` (message) · `hivas` (call) · `nemfogadott` (missed call) · `ertesites` (notifications) · `csenges` (nearby ring)

The test number (`5550000`) answers calls and replies to messages. Turn it off on live servers.

### Exports

```lua
exports.origin_phone:GetNumber(source)
exports.origin_phone:GetSource(number)
exports.origin_phone:IsInCall(source)
exports.origin_phone:SendMessage(fromNumber, toNumber, text)
exports.origin_phone:Notify(source, title, text, app)

exports.origin_phone:IsOpen()
exports.origin_phone:Open(app)
exports.origin_phone:Close()
```

---

## License

MIT © 2026 Origin Shop (FIVEM READY SCRIPT). Free to use, modify and share – please keep the copyright notice.
