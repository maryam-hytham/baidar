# Baidar (بيدر)

**From deep roots to smart futures.**

Baidar is a Flutter + Firebase app for farmers. A field station measures the soil; Baidar turns those
readings into simple, explained advice on **fertilizer** and **irrigation**, in **Arabic and English**.

- Two trained models (XGBoost for fertilizer, LightGBM for irrigation) run **on the phone**, offline.
- Every result says **why**: the readings that drove the model, each reading against its normal range,
  and what a low or high value means.
- Field stations send data through **ThingSpeak**; the farmer only scans the device's QR code.
- **Live weather** (Open-Meteo, free, no key) feeds rainfall and sunshine into the irrigation model.
- Warnings and today's advice on Home; a Dashboard with charts; past seasons on each field.

> Soil Health and Crop Recommendation are in the design but their models are not added yet; their
> screens show "Coming soon".

---

## Contents
1. [How it works](#how-it-works)
2. [The models](#the-models)
3. [Explanations: why the app says what it says](#explanations)
4. [Crops and soil types](#crops-and-soil-types)
5. [Weather](#weather)
6. [Devices and ThingSpeak](#devices-and-thingspeak)
7. [Setup](#setup)
8. [Running in VS Code and the emulator](#running-in-vs-code-and-the-emulator)
9. [Testing](#testing)
10. [Screens](#screens)
11. [Data model (Firestore)](#data-model-firestore)
12. [Project layout](#project-layout)
13. [Security](#security)
14. [Is it ready for farmers?](#is-it-ready-for-farmers)
15. [Design](#design)
16. [ملخص بالعربي](#ملخص-بالعربي)

---

## How it works

```mermaid
flowchart LR
  S[Field station<br/>BDR-0001] -- every few minutes --> T[(ThingSpeak channel)]
  A[Baidar app] -- reads new entries every minute<br/>while open --> T
  A -- looks up device → channel --> R[(Firestore: stations)]
  A -- saves readings + results --> F[(Firestore: users/…)]
  W[Open-Meteo weather] --> A
  A --> M{{Models on the phone<br/>XGBoost · LightGBM}}
  M --> UI[Home · Dashboard · Fertilizer · Irrigation · Fields]
```

1. The field station posts a reading to its ThingSpeak channel: fields 1–8 = pH, EC, N, P, K,
   soil moisture %, air temperature °C, air humidity %.
2. While the app is open, it checks the channel **when a field is opened and every minute**. New
   entries are saved to Firestore (one document per entry, so nothing is saved twice). On the
   first connection it imports the last 100 entries, so the Dashboard has history straight away.
3. For each reading the app runs both models (with today's weather for recent readings) and
   updates Home, the Dashboard and the alerts. Results are worked out when shown, not stored.

---

## The models

Trained by the Baidar team (see `2models_new_documentation.docx`) and shipped as `.pkl` bundles
(scaler + model + label encoders). Flutter cannot load `.pkl`, so `tool/export_models.py` exports
each bundle to JSON (`assets/models/`), and `lib/logic/ml.dart` evaluates the trees in pure Dart.
The tests check that the Dart predictions match the Python `.pkl` predictions (to 1e-5).

| | Fertilizer | Irrigation |
|---|---|---|
| Algorithm | PSO-tuned **XGBoost** (149 trees × 27 classes, depth 9) | PSO-tuned **LightGBM** (146 trees × 4 classes, 67 leaves) |
| **Test accuracy** | **95.13 %** | **98.17 %** |
| Weighted F1 | 0.9507 | 0.9817 |
| Cross-validation accuracy | 93.69 % | 98.36 % |
| Inputs | N, P, K (mg/kg), temperature, humidity, soil moisture, soil type, crop | soil moisture, temperature, humidity, rainfall, sunshine hours, ET₀, crop, soil type |
| Output | one of 27 fertilizers (duplicate labels merged in the app, e.g. "Dap" = "18:46:00 Npk") | 0 none (>60 %) · 1 low (40–60 %) · 2 medium (20–40 %) · 3 urgent (<20 %) |
| Weakest class | Urea (F1 0.84) | Medium (F1 0.97) |

Accuracy is from the documentation (held-out 20 % of the SMOTE-augmented training data) and is also
shown in the app under **Settings → About the models**.

**What the accuracy does *not* tell you.** Both models were trained on public datasets from India,
mostly synthetic after SMOTE, and have not yet been validated on farms in Oman. EC (salinity) and pH
are not model inputs. Date palm, cucumber, mango and lime are not in the training data.

**App rules around the models (from the documentation):**
- **Fertilizer lock:** no fertilizer advice when soil moisture < 20 % or irrigation is *urgent*.
- **Input ranges:** values outside N 0–140, P 0–145, K 0–205, temperature 0–50 °C (0–55 for
  irrigation), humidity and moisture 0–100 %, rainfall 0–500 mm, sunshine 0–16 h are clipped, and
  the farmer is told to check the device.
- **ET₀:** the irrigation model was trained with an ET₀ computed by `predict_irrigation()` with fixed
  constants; that function was not available, so the app uses the training mean (0.70). Probing
  shows the model barely depends on it. Replace it in `irrigationInputs()` when the function is known.

**Updating a model after retraining:**
```
python tool/export_models.py assets/models fertilizer_winner_bundle.pkl irrigation_winner_bundle.pkl
move assets\models\model_cases.json test\fixtures\
flutter test
```
(Needs `joblib scikit-learn xgboost lightgbm numpy`.) Update the accuracy numbers in
`lib/logic/analysis.dart` (`fertAccuracy`, `irrAccuracy`).

---

## Explanations

Every result can be justified to the farmer:

1. **What the model looked at most.** For the chosen class, the app adds up how each input changed
   the score along each tree's decision path (Saabas contributions; the same as XGBoost
   `pred_contribs(approx_contribs=True)`, which the tests check). The top 3 positive inputs are shown,
   e.g. *"Nitrogen: 34 mg/kg (Low)"*, *"Soil moisture: 32 %"*.
2. **Your readings table** (Home, Fertilizer, Irrigation): reading · your value · normal range ·
   status (Low / Normal / High), then *"What this means"* for each reading outside the normal range.
3. **What the fertilizer gives** the soil (e.g. *Urea: nitrogen only, used when nitrogen is low*).
4. **Why this watering level**, with the documented share of the crop's daily water use
   (low 25–30 %, medium 50–75 % within 24 h, urgent 100 % now).

Normal ranges (documentation §2.1–2.3, FAO / IPNI):

| Reading | Low | Normal | High |
|---|---|---|---|
| Nitrogen N (mg/kg) | < 40 | 40–80 | > 80 |
| Phosphorus P (mg/kg) | < 25 | 25–50 | > 50 |
| Potassium K (mg/kg) | < 100 | 100–200 | > 200 |
| Soil moisture, fertilizer (%) | < 20 (lock) | 20–50 | > 50 (leaching) |
| Soil moisture, irrigation (%) | < 40 | 40–60 | > 60 |
| Air temperature (°C) | < 15 | 15–30 | > 30 (> 35 heat stress) |
| Air humidity (%) | < 30 | 30–70 | > 70 (> 80 fungus risk) |

No generative AI is used: the advice text is written from the documentation's tables, and the
decisions come from the two trained models.

---

## Crops and soil types

The app offers **only crops and soil types that both models were trained on**, so neither model has
to guess:

- **Crops (12):** wheat, barley, maize, rice, millets, sugarcane, cotton, soybean, groundnut, pulses,
  oil seeds, tobacco.
- **Soil types (5):** sandy, loamy, clayey, black, red.

Fields saved by older versions with other crops (e.g. tomato) still work: the fertilizer model knows
tomato, while the irrigation model uses its fallback crop. Home then shows *"Update this field's crop or
soil"*, and **Fields → ⋮ → Edit field** fixes it. To add crops, retrain the models with them and add
them to `crops` in `lib/logic/analysis.dart`.

---

## Weather

`lib/services/weather.dart` calls [Open-Meteo](https://open-meteo.com) (free, no API key) for the
field's location. It gets today's min/max temperature, rain today and tomorrow, sunshine hours and
humidity, and caches them for an hour.

- **Irrigation model:** rainfall and sunshine hours come from today's weather for readings taken in
  the last 6 hours. Older readings, or no internet, use the bundle's fallbacks (50 mm, 8 h). The
  Irrigation screen says which was used.
- **Alert:** more than 25 mm of rain today + tomorrow → *"you can skip or delay watering 24–48 h"*
  (documentation §2.3.2).
- **Shown in:** a "Weather today" card on Irrigation and a weather tile on the Dashboard.

---

## Devices and ThingSpeak

Farmers never see ThingSpeak. Each station has an ID printed on it (and in its QR code), e.g.
`BDR-0001`. The admin links the ID to its channel once, in the Firebase console:

1. **Firestore → `stations` collection → document ID = device ID** (e.g. `BDR-0001`).
2. Fields (strings): `channelId` (e.g. `3590411`) and `readKey` (only for a private channel).

The farmer then scans the QR code (or types the ID) on **Pair device**. An ID that is not in
`stations` is refused ("device not recognized"). A device can belong to one account only.

**Test channel used during development:** `BDR-0001` → channel `3590411` ("Baidar Station BDR-0001",
private). It was seeded with 57 synthetic readings over 7 days by a script, and is not real sensor
data. To send a reading by hand, open (with the channel's **Write** key):
```
https://api.thingspeak.com/update?api_key=WRITE_KEY&field1=7&field2=1&field3=40&field4=50&field5=30&field6=40&field7=28&field8=60
```
Free ThingSpeak accounts accept one update every 15 s.

**Demo without a channel:** add a `stations` document with no `channelId` (e.g. `DEMO-001`, any field).
It pairs, and **Send test reading** fills it with random data.

---

## Setup

1. Create a Firebase project. Turn on **Authentication → Email/Password** and create a
   **Firestore** database.
2. Install the CLIs (once):
   ```
   npm install -g firebase-tools
   dart pub global activate flutterfire_cli
   firebase login
   ```
3. Connect the app (this writes `lib/firebase_options.dart` and `android/app/google-services.json`):
   ```
   dart pub global run flutterfire_cli:flutterfire configure --project=<project-id>
   ```
4. Deploy the security rules: `firebase deploy --only firestore:rules`
5. Add at least one document to `stations` (see above).
6. `flutter pub get` then `flutter run`.

> **Windows:** keep the project in a short path such as `C:\dev\baidar`. Long paths break
> `flutter build` ("Directory listing failed", "Could not write file").

---

## Running in VS Code and the emulator

1. **Open the folder:** `code C:\dev\baidar`. The Dart and Flutter extensions must be installed;
   they activate once a folder with `pubspec.yaml` is open.
2. **Accept the Android licences, once:** `flutter doctor --android-licenses`.
3. **Pick a device:** click the device name at the bottom-right of VS Code, or press
   `Ctrl+Shift+P` → **Flutter: Select Device**, then choose an emulator (e.g. **Pixel 8**) or
   **Chrome**. From a terminal: `flutter emulators --launch Pixel_8`.
4. **Run:** press **F5**. Saving a file hot-reloads the app.
5. **Browser:** `flutter run -d chrome` or `flutter build web` (output in `build/web`).

Emulators can't scan real QR codes, so type the device ID instead.

---

## Testing

```
flutter test                                   # 23 app tests
flutter test test/scenarios_test.dart          # prints model results for 9 example readings
$env:TS_CHANNEL='3590411'; $env:TS_READ_KEY='…'; flutter test test/thingspeak_live_test.dart
```

The tests cover:
- **Model parity:** both models match the Python `.pkl` on 40 inputs each, and the fertilizer
  explanations match XGBoost's.
- **Documentation test cases:** TC-F01 (N 40, P 50, K 30, sandy, wheat) returns **Urea**, and TC-F08
  returns **10-26-26**.
- **App rules:** fertilizer lock, clipping, alerts, the reference table, crop and soil lists, weather
  inputs, and ThingSpeak parsing.

Model results on example readings (`scenarios_test.dart`):

| Case | N/P/K | Moisture | Irrigation | Fertilizer |
|---|---|---|---|---|
| Dry soil | 60/40/45 | 15 % | **urgent** 100 % | locked |
| Medium | 60/40/45 | 30 % | **medium** 100 % | urea 67 % |
| Wet soil | 60/40/45 | 70 % | **none** 100 % | urea 69 % |
| TC-F01 | 40/50/30 | 40 % | medium 51 % (boundary) | **urea 100 %** |
| Low N | 10/80/100 | 35 % | medium | 10-26-26 71 % |
| Low K | 70/45/10 | 45 % | low | **MOP 100 %** |

---

## Screens

Bottom tabs: **Home · Dashboard · Fields**. The top bar has the language button, the
**notifications bell** (with the number of new warnings) and **Settings** (gear).

- **Home:** what to do today on the selected field, on one phone screen without scrolling. Pull
  down to fetch the newest readings.
  - **Greeting and date**, then one pill per field to switch quickly (and "Add field").
  - **Greeting over a drawn farm:** an animated scene that follows the time of day (morning,
    day, evening, night with stars) and today's weather (clouds, rain), with crops moving in the wind.
  - **Today's alerts first:** watering, the fertilizer, then every other warning (low nitrogen,
    heat, device offline…), most urgent first, each with its own icon. A pulsing dot and "X need
    attention" show when something is wrong. Each alert has **Why? ›**: tap it for the page that
    explains the reason. More than four link to the notifications page.
  - **Field row:** a round picture of the crop, the field's name with a device dot, the **town and
    region** of its location (for example "Sohar, Shamal al Batinah"), crop · soil · area, and how
    many days since planting. Tap it for **Field info**.
  - **Listen** (next to the greeting): reads the field and today's alerts aloud in Arabic or
    English, using the phone's text-to-speech voice.
  - **Motion:** sections fade in one after another, numbers count up, the moisture line draws
    itself, the crop picture flies into Field info, and pages fade forward. All of it is turned off
    when the phone asks for reduced motion.
  - **Three tiles:** soil moisture with a **7-day line chart** (tap for the Dashboard charts), the
    weather (opens the 5-day forecast), and Readings (how many are normal). Readings opens a page
    with colour-coded tiles, what each out-of-range value means, and the normal-range table.
- **Field info** (from the field row, or a field on the Fields tab): crop photo with the name and
  place, **This season** (the crop and when it was planted), everything the farmer entered (crop,
  soil, area, planting date, device) with an icon each, and a map of the location.
- **I harvested / change crop** (Field info, or the field's menu on Fields): the farmer says when
  they harvest. They pick the new crop (with its picture) and the planting date; the field starts a
  new season and the old crop is listed under **Past seasons** on Field info ("Wheat · Harvested 4
  December 2026"). There
  is no harvest countdown: crops and seasons vary too much to guess the date.
  The place name comes from the field's saved coordinates through BigDataCloud's free reverse
  geocoding (no key), is saved on the phone, and falls back to the coordinates offline.
- **Look:** cream background (#FEFAE0), a floating bottom bar with 16px rounded corners, the
  brand name in Poppins, 12px between the top-bar buttons, and crop pictures as the crop icons.
- **Weather:** today (temperature, rain, sunshine, humidity), the next 5 days with rain amounts and
  temperature bars, the rain warning, and how the weather changes the advice. From Open-Meteo.
- **Notifications (bell):** every alert for every field, grouped by field, newest warnings marked
  "New". Filters: All · Need action · Advice. Tap an alert for its details page. Opening the page
  marks the warnings as seen; the same warning counts as new again the next day.
- **Dashboard:**
  - Key numbers: moisture, irrigation, fertilizer, warnings, device, readings count, weather.
  - Charts: moisture (with the normal band and the urgent line), N/P/K, temperature and humidity.
  - Share of time in each watering level, for 24 h, 7 days or 30 days.
- **Fields:** one card per field with its device. You can pair or unpair, edit the field, enter
  values by hand, or delete it. Test readings appear only for demo devices with no data source.
- **Fertilizer and Irrigation** (opened from Home):
  - The result with its confidence.
  - Why it was chosen.
  - The readings table and today's weather.
  - The model, its accuracy and where each input came from.
- **Settings:** language, account, **About the models** (accuracy and limits), **Privacy and
  security** with **Delete my account**, help, feedback.

Removed as not useful yet: the separate Devices tab (now in Fields), the Soil Health and Crop cards
that only said "Coming soon", the notification switches (no push notifications exist yet), and
duplicated result cards.

---

## Compared with other farm apps

What leading farm apps do well, and where Baidar stands after version 1.6.0:

| What farmers get elsewhere | Example apps | Baidar |
|---|---|---|
| The day's answer first, in one or two taps | Fasal (UX study), CropX | Home opens on **Today's alerts**, most urgent first, each with **Why?** to see the reason |
| Weather forecast for the next days | Plantix (5 days), Fasal | 5-day forecast page from the weather tile, with rain warnings |
| Moisture status at a glance (refill / optimal / full) | CropX | Moisture tile with a 7-day chart and the healthy band |
| Fields shown by place, with their details | CropX, Agrivi | Town and region of each field, and a Field info page with a map |
| Alerts when something needs action | Plantix, CropX | Notifications page with a badge, grouped by field |
| Local languages, and voice for people who prefer listening | Plantix (18 languages), Farmerline (voice) | Arabic and English, and a **Listen** button that reads today's advice aloud |
| Large, readable text outdoors | Fasal (UX study) | Big headline numbers; small text kept to secondary details |
| Photos that make screens recognisable | Most consumer farm apps | A photo of the field's crop on the field card, and photos on sign-in, irrigation, fertilizer and empty pages |
| Disease diagnosis from a photo | Plantix, Agrio | Not yet (no model) |
| Market prices, community forum | Plantix, agritech dashboards | Not yet |
| Fully offline use | Agrivi, FarmRaise | Partly: the phone app shows the last saved data offline |

Sources: [Plantix (FAO Agritech Observatory)](https://agritechobservatory.review.fao.org/en/plantix-crop-doctor),
[Plantix in Uganda (Monitor)](https://monitor.co.ug/uganda/magazines/farming/plantix-the-agronomist-mobile-app-changing-farmers-fortunes-4354932),
[Fasal UX case study](https://medium.com/fasalapp/helping-horticulture-farmers-to-analyze-farm-data-and-take-better-decisions-a-ux-case-study-e69b2a35b72a),
[CropX product brochure](https://cropx.com/wp-content/uploads/2023/02/CropX-System-Product-Brochure_Email-4.pdf),
[GSMA AgriTech UX Design Guidebook](https://www.gsma.com/solutions-and-impact/connectivity-for-good/mobile-for-development/gsma_resources/agritech-ux-design-guidebook/),
[Farmerline (GSMA)](https://www.gsma.com/solutions-and-impact/connectivity-for-good/mobile-for-development/mobile-for-development-2/agronomic-advisory-enhanced-by-ai-insights-from-farmerline/).

## Photos

Free photos from [Unsplash](https://unsplash.com/license) (Unsplash License: free to use, no permission
needed), in `assets/photos/`, 900 px wide:

| File | Used for | Photographer |
|---|---|---|
| wheat.jpg | Wheat, barley, millets | [Melissa Askew](https://unsplash.com/photos/wheat-field-y4xZxzN754M) |
| maize.jpg | Maize, sugarcane | [Nadine Redlich](https://unsplash.com/photos/corn-fields-during-golden-hour-SEF34uHb1jE) |
| rice.jpg | Rice | [Declan Sun](https://unsplash.com/photos/golden-rice-stalks-in-green-field-wnIeCBJfUYM) |
| cotton.jpg | Cotton | [Trisha Downing](https://unsplash.com/photos/field-of-cotton-trees-pyud8ZaVq4I) |
| greens.jpg | Soybean, pulses, groundnut, oil seeds, tobacco | [Mihajlo Sivč](https://unsplash.com/photos/rows-of-green-crops-stretch-towards-a-clear-blue-sky-jUM_LTQfLY4) |
| farm.jpg | Sign-in and sign-up | [Ivan Bandura](https://unsplash.com/photos/aerial-view-of-green-field-gkzByAvMki8) |
| irrigation.jpg | Irrigation page | [Bernd Dittrich](https://unsplash.com/photos/a-field-is-being-irrigated-with-sprinklers-sktVzTJcGAs) |
| sprout.jpg | Fertilizer page, "add your first field" | [Roman Synkevych](https://unsplash.com/photos/green-plant-sprouting-at-daytime-fjj7lVpCxRE) |

## Data model (Firestore)

| Path | Contents |
|---|---|
| `users/{uid}` | name, email, notification switches |
| `users/{uid}/fields/{fieldId}` | name, lat/lng, area (dunum), crop, soil, season start/length, `deviceId` |
| `users/{uid}/fields/{fieldId}/readings/{id}` | `ts, ph, ec, n, p, k, moisture, om, temp, humidity, source` (`ts_<entry>` ids for ThingSpeak) |
| `users/{uid}/history/{id}` | Harvests: `fieldId, fieldName, type ('harvest'), resultKey (old crop), model (new crop), ts`. Older app versions also logged one fertilizer and one irrigation result per reading here; the app no longer writes or shows those. |
| `devices/{deviceId}` | `ownerId, name, fieldId, lastSeen, channelId, readKey` (one owner per device) |
| `stations/{deviceId}` | admin registry: `channelId`, `readKey` (read-only for the app) |
| `feedback/{id}` | feedback from Settings |

---

## Project layout

```
lib/
  main.dart, app.dart          entry, onboarding and sign-in gates
  theme.dart                   brand colours and fonts
  l10n/strings.dart            every English / Arabic string
  models/models.dart           Field, Device, Reading (+ ThingSpeak parsing), Weather
  logic/ml.dart                tree-model runner (XGBoost / LightGBM JSON) + contributions
  logic/analysis.dart          inputs, crops/soils, fertilizer & irrigation results, accuracy
  logic/reference.dart         normal ranges and their meanings
  logic/alerts.dart            warnings and today's advice
  services/db.dart             Firestore
  services/thingspeak.dart     channel sync
  services/weather.dart        Open-Meteo
  services/place.dart          town and region of a field (BigDataCloud reverse geocoding)
  screens/                     one file per screen
  widgets/                     shared widgets, readings table
assets/models/                 exported models (JSON)
tool/export_models.py          .pkl → JSON exporter
test/                          unit, parity, scenario and live tests
firestore.rules                security rules
```

---

## Security

**Database rules** (`firestore.rules`):
- Each farmer can read and write only their own data.
- Every write is checked against an allow-list of fields, with types and sizes, so a modified app
  can't store junk, extra fields or huge documents.
- Readings must be numbers, and history entries must use known types.

**Devices and keys:**
- A device can only be paired if the admin registered it in `stations`, and only one account can
  own it.
- A ThingSpeak read key can be read only by the device's owner, or by anyone signed in while the
  device is still unpaired, so it can be paired.
- `stations` can't be listed or written from the app.
- Read keys are no longer copied onto devices, and old copies are removed automatically.
- No keys are in the code. The live test reads them from environment variables.

**Rule tests:** `tool/rules-test` runs **32 tests** against the local Firestore emulator (never the
real database): `cd tool/rules-test && npm install && firebase emulators:exec --only firestore "npm test"`.

**Accounts:**
- Passwords need at least 8 characters, with letters and a number.
- **Settings → Delete my account** deletes the account and all its data (fields, readings, history,
  devices, profile). It asks for a recent sign-in first.

**Android:**
- Release builds are signed with the Baidar upload key (`android/key.properties` points to
  `C:/dev/baidar-keys/`). Both are outside Git. **Back up `C:\dev\baidar-keys`**: without it you
  can't publish updates on Google Play.
- App-data backup is off, and plain-HTTP traffic is blocked.
- Release builds are obfuscated:
  `flutter build apk --release --split-per-abi --obfuscate --split-debug-info=build/symbols`.

**Website:** Firebase Hosting serves HTTPS only, with HSTS, `nosniff`, `X-Frame-Options: DENY`, a
strict referrer policy and a permissions policy (camera and location for this site only).

**Firebase config:** `firebase_options.dart` and `google-services.json` are public client config,
not secrets.

**Still recommended for production:**
- **Firebase App Check:** needs reCAPTCHA and Play Integrity keys set up in the Firebase console.
- **Server-side ThingSpeak reading:** keeps read keys off phones entirely.

---

## Is it ready for farmers?

**Ready for:** demos and a supervised pilot with a few farmers.
**Not yet ready for:** unsupervised use by many farmers. What's missing, by priority:

| # | Gap | Why it matters | Fix |
|---|---|---|---|
| 1 | Readings are pulled only while the app is open | an urgent watering need is missed if nobody opens the app | scheduled Cloud Function reading ThingSpeak (Firebase **Blaze** plan) |
| 2 | No push notifications | warnings don't reach a closed app | Firebase Cloud Messaging from the same function |
| 3 | Models not validated in Oman (India data, mostly synthetic) | advice may not fit local soils and crops | field trial and agronomist review; retrain with local data |
| 4 | EC (salinity) and pH not used by the models | salinity matters in Al-Batinah | add them in the next training (documentation §7.3) |
| 5 | Soil Health and Crop models missing | two features show "Coming soon" | add the models |
| 6 | ET₀ is a fixed value | small effect, but not real | port `predict_irrigation()`'s ET₀ |
| 7 | Not tried with the real station and a real phone | sensor units and calibration may differ (mg/kg) | test with the hardware |
| 8 | Release basics | | App Check, a published privacy policy page, crash reporting, store listing, Arabic text review |

---

## Design

- **Brand** from the design guide:
  - Logo files in `assets/logo*.png`, made transparent from the real logo; `assets/icon/` holds the
    app icon.
  - Palette #9B5B24 · #DDA15B · #FEFAE0 · #90A366 · #475835.
  - Poppins for English, Cairo for Arabic.
- **Changes from the wireframes:**
  - The bottom bar has icons, and Settings is a gear icon.
  - Sign-in and password reset use email only, because Firebase can't send reset links to usernames
    or phone numbers.
  - Home has extra states for "no fields" and "waiting for the first reading", plus a field switcher.
  - Add Field asks for crop, soil and season.
  - Pair accepts a typed ID.
  - The readings table and its explanations are on every result.
  - Warnings and advice moved to Home, and a Dashboard tab was added.

---

## ملخص بالعربي

**بيدر** تطبيق للمزارعين بالعربي والإنجليزي. محطة الحقل ترسل قراءات التربة إلى ThingSpeak، والتطبيق
يقرأها كل دقيقة ما دام مفتوحاً، ويحفظها في Firebase. ثم يشغّل النموذجين على الهاتف، ويعرض نصيحة
**التسميد** و**الري** مع **السبب** و**المدى الطبيعي** لكل قراءة.

- **دقة النموذجين** (من ملف التوثيق، على 20% من البيانات لم يرها النموذج):
  - التسميد (XGBoost): **95.13%**.
  - الري (LightGBM): **98.17%**.
  - البيانات من الهند وأغلبها مولّد بـ SMOTE، ولم تُختبر النماذج بعد في مزارع عُمان.
- **المحاصيل:** 12 محصولاً تدرب عليها النموذجان فقط، وخمسة أنواع تربة.
- **الطقس:** من Open-Meteo مجاناً. الأمطار وساعات الشمس تدخل في نموذج الري، وهناك تنبيه عند توقع أكثر
  من 25 ملم من الأمطار.
- **الرئيسية:** مشهد مزرعة مرسوم ومتحرك حسب الوقت والطقس، ثم **تنبيهات اليوم** (الري، السماد، ثم الباقي) وكل تنبيه فيه "ليش؟" يفتح السبب،
  ثم صف الحقل باسم المنطقة من موقعه (مثل "صحار، شمال الباطنة") وعدد الأيام من الزراعة، ثم الرطوبة مع رسم 7 أيام.
- **الحصاد:** ما في عدّ تنازلي للحصاد. المزارع يضغط "حصدت / غيّرت المحصول"، يختار المحصول الجديد وتاريخ
  الزراعة، ويبدأ موسم جديد ويظهر المحصول القديم في "المواسم السابقة" داخل معلومات الحقل. ألغيت صفحة السجل لأنها كانت
  تكرر نتيجة كل قراءة بدون فائدة للمزارع، والرسوم في "المتابعة" تعرض التغيّر مع الوقت.
- **الأجهزة:** المسؤول يسجّل رقم الجهاز ورقم قناته في `stations`، والمزارع يمسح رمز QR فقط.
- **قبل الاستخدام الواسع** (التفاصيل في "Is it ready for farmers?"):
  - سحب القراءات من سيرفر، أي Cloud Function، ويحتاج خطة Blaze.
  - إشعارات تصل للهاتف.
  - تجربة ميدانية في عُمان.
