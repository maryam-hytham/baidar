# Baidar (بيدار)

## Version 2.0 (merged)

- **The name.** In Oman, *al-baidar* (البيدار) is the person who looks after a farm: he waters it from the
  falaj, climbs the palms and is paid with one bunch of dates from every palm (عذق البيدار). The app does the
  same work with soil sensors. The Home scene shows date palms and a falaj with running water.
- **Home is the dashboard**: rings, a week chart, plant-food bars and a season timeline in the app's olive and
  sand colours. A card with a problem turns orange (needs attention) or red (act now), shows what is wrong in
  a coloured band, and moves to the top.
- **Live vs on request**: Irrigation and Soil Health run on every reading; Fertilizer and Crop run when the
  farmer taps *Check now* (`lib/widgets/farm_dashboard.dart`).
- **Demo** (`lib/screens/demo_screen.dart`, from the login screen and Settings): Farmer and Admin roles on the
  live public ThingSpeak channel of station BDR-0003. No account; nothing is saved.
- Merged the friend's version (Soil Health, Soil Score and Crop models, quick check, admin lab, SMS) with
  1.6.3 (photos, weather, place names, animations, iPhone Firebase fix). Tabs: Home, Manual, Fields; History
  is in Settings.
