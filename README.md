# Baidar (بيدر)

Flutter + Firebase app that turns a field station's soil readings into simple advice on
**Soil Health, Crop Recommendation, Fertilizer and Irrigation** — in English and Arabic (RTL).

## Setup

1. Create a project in the [Firebase console](https://console.firebase.google.com).
   - **Authentication → Sign-in method:** enable *Email/Password*.
   - **Firestore Database:** create a database.
2. Install the CLIs (once):
   ```
   npm install -g firebase-tools
   dart pub global activate flutterfire_cli
   firebase login
   ```
3. In this folder, connect the app (this overwrites `lib/firebase_options.dart`):
   ```
   flutterfire configure
   ```
4. Deploy the security rules:
   ```
   firebase deploy --only firestore:rules
   ```
5. Run it:
   ```
   flutter pub get
   flutter run
   ```

Until step 3 is done the app shows a "Firebase is not set up yet" screen.

> **Windows note:** if `flutter` fails with *"Directory listing failed … FlutterGeneratedPluginSwiftPackage"*
> or *"Could not write file … build\…"*, the folder path is too long for Windows. Move the project
> to a short path such as `C:\dev\baidar`.

## Devices and ThingSpeak (admin setup)

Farmers never see ThingSpeak. Each field station has an ID printed on it (and in its QR code), for example
`BDR-0001`. The station sends its readings to its own ThingSpeak channel. As the admin, you link the ID to the
channel once:

1. Firebase console → **Firestore Database** → **Start collection** `stations`.
2. Document ID = the device ID (e.g. `BDR-0001`). Fields: `channelId` (string, e.g. `2712345`) and, if the
   channel is private, `readKey` (string).

The farmer scans the QR code (or types the ID) on **Pair device**. The app looks up `stations/{id}`, copies the
data source onto their device, and from then on pulls new channel entries when the field is open and every
minute after that. An ID that is not in `stations` is rejected ("device not recognized").

Channel fields: 1 pH · 2 EC · 3 N · 4 P · 5 K · 6 soil moisture % · 7 temperature °C · 8 humidity %.
Test entry (use the channel's *Write* API key):
`https://api.thingspeak.com/update?api_key=WRITE_KEY&field1=7.1&field2=1.2&field3=60&field4=40&field5=45&field6=38&field7=27&field8=60`

For a station with no channel yet (demo), add the `stations` document without `channelId`; it pairs, and
**Send test reading** fills it with random data.

**Production note:** readings are pulled by the app, so they only arrive while someone has the app open.
For 24/7 collection and to keep read keys off phones, move `ThingSpeak.sync` into a scheduled Cloud Function
(needs the Firebase Blaze plan).

## Project layout

```
lib/
  main.dart, app.dart        entry point, auth gate, onboarding gate
  theme.dart                 colours & fonts from the wireframes
  l10n/strings.dart          every EN / AR string
  models/models.dart         Field, Device, Reading, HistoryEntry, Weather
  logic/analysis.dart        the four recommendation engines (pure Dart, unit tested)
  services/db.dart           Firestore reads/writes
  services/weather.dart      Open-Meteo forecast (free, no key)
  screens/                   one file per screen
  widgets/common.dart        cards, chips, scales, header, FieldScope (live data)
test/widget_test.dart        tests for the analysis logic
firestore.rules              security rules
```

## Data model (Firestore)

| Path | Contents |
|---|---|
| `users/{uid}` | name, email, notification switches |
| `users/{uid}/fields/{fieldId}` | name, lat/lng, area (dunum), crop, soil type, season start/length, `deviceId` |
| `users/{uid}/fields/{fieldId}/readings/{id}` | `ts, ph, ec, n, p, k, moisture, om, temp, humidity, source` |
| `users/{uid}/history/{id}` | `fieldId, fieldName, type, resultKey, model, ts` |
| `devices/{deviceId}` | `ownerId, name, fieldId, lastSeen, channelId, readKey` — one owner per device |
| `stations/{deviceId}` | admin-only registry: `channelId`, `readKey` (read-only for the app) |
| `feedback/{id}` | user feedback from the Menu |

**Real field stations** should not write to Firestore directly. Send readings to a Cloud Function
(HTTPS) that looks up `devices/{deviceId}` → `ownerId` + `fieldId`, writes the reading to
`users/{ownerId}/fields/{fieldId}/readings`, updates `lastSeen`, and writes the four History entries
(port `analyze()` from `lib/logic/analysis.dart`, or call it from a Dart backend).

## How the recommendations work

| Screen | Model | Inputs |
|---|---|---|
| **Fertilizer** | XGBoost (`fertilizer_winner_bundle.pkl`) | N, P, K, temperature, humidity, moisture, soil type, crop |
| **Irrigation** | LightGBM (`irrigation_winner_bundle.pkl`) | moisture, temperature, humidity, rainfall\*, sunlight\*, ET₀\*, crop, soil type |
| Soil Health, Crop | not added yet (screens show "Coming soon") | |

\* fixed defaults for now: the bundle's fallback rainfall (50) and sunlight (8 h), and the training mean for ET₀.

The trained bundles are exported to `assets/models/*.json` (scaler + trees + label names) and run on the
phone in pure Dart (`lib/logic/ml.dart`), so no server is needed. `test/widget_test.dart` checks the Dart
predictions against the Python `.pkl` predictions. Crops/soils in *Add field* are mapped to the training
labels in `lib/logic/analysis.dart`; a crop that is not in the training data uses the bundle's fallback code.
Fertilizer stays **locked** (wireframe rule) when moisture < 20 % or the irrigation model says *urgent*.

**Explanations.** Every result says why, in plain words:
- the readings that pushed the model most toward its answer: per-feature contributions along each tree's
  decision path (Saabas, the same as XGBoost `pred_contribs(approx_contribs=True)`, which the tests check);
- each nutrient/condition as Low / Medium / High using the reference ranges in the models' documentation;
- what the chosen fertilizer gives the soil, and the watering band for the irrigation class
  (>60 % none · 40–60 % low · 20–40 % medium · <20 % urgent) with the documented share of crop water use;
- notes from the documentation's tables (e.g. dry air → urea can volatilise; >35 °C → water more often).
Inputs outside the documented ranges (N 0–140, P 0–145, K 0–205 …) are clipped and the user is told.

Re-export after retraining: `python tool/export_models.py assets/models fert.pkl irr.pkl`, then move
`assets/models/model_cases.json` to `test/fixtures/` and run `flutter test`.

To update a model, re-export it to the same JSON format and replace the file in `assets/models/`.

## Design

- Brand from the design guide: logo (assets/logo*.png, made transparent from the real logo), palette #9B5B24 · #DDA15B · #FEFAE0 · #90A366 · #475835, Poppins (English) and Cairo (Arabic).
- Tabs: Home · Dashboard · Fields · Devices · History. Settings is the gear icon in the header.
- Home shows the field's warnings and today's advice, the results, and a readings table (value · normal range · status · what it means).
- Dashboard: key numbers plus charts of moisture (normal band and urgent line), N/P/K, temperature and humidity, and the share of time in each watering level, over 24 h / 7 days / 30 days.

## Changes from the wireframes

- **Icons in the bottom bar** and a **menu button (☰)** in the header — the wireframes had a Menu page
  but no way to reach it.
- **Email-only sign-in / password reset.** Firebase can't send reset links to usernames or phone
  numbers, so "Username, Email or Phone" became *Email*; Sign Up asks for name + email + password.
- **Two extra Home states:** *no fields yet* (with "Add field") and *device paired, waiting for first reading*.
- **Field switcher** (⇄ next to the field name) when you have more than one field.
- **Add Field asks for crop, soil type and season** — the Irrigation/Fertilizer screens need them
  ("Used: soil [type] · crop [crop]"), and Season progress needs the start date. Area is in dunums.
- **Pair Device** also accepts a typed device ID (for when the camera can't scan) and lets you pick the field.
- **Crop screen** shows the 3 next-best crops; the *Can I grow?* check uses a crop picker.
- **Fertilizer** shows the actual mg/kg next to each nutrient bar.
- **History** has type filters; **Export** shares a CSV.
- Every card on Home opens its detail page (not only the urgent one); urgent/critical cards still
  show the large "View details" button.
- Notification switches are saved per user; sending push notifications needs Firebase Cloud
  Messaging plus a scheduled function (not included).
