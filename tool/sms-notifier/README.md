# Baidar SMS notifier

The Baidar app never sends SMS itself. When an urgent alert happens (watering needed today, or critical soil
health) for a user who saved a phone number and turned on SMS alerts, the app adds a message to the Firestore
collection `smsQueue`. This small program watches that collection and sends each message through an SMS
provider. It runs on your own computer, so it needs no paid Firebase plan.

**It only sends while it is running on your computer, and only for readings the app has already received.**
The app receives station readings while it is open (it pulls them from ThingSpeak), so an alert cannot go out
if nobody has the app open. Sending alerts when the app is closed would need the models to run on a server,
which is a separate, larger step.

## Set up (once)

1. **Service account key.** In the Firebase console open Project settings → Service accounts → Generate new
   private key. Save the file in this folder as `serviceAccountKey.json`. It gives full access to your project:
   keep it private and never commit it (`.gitignore` already excludes it).
2. **Install.** In a terminal in this folder: `npm install`
3. **Deploy the rules** from the project folder: `firebase deploy --only firestore:rules`
4. **Try it without sending anything.** Run `npm start`. In the app, save a phone number, turn SMS alerts on,
   and press **Send a test SMS**. The terminal prints `[dry run] SMS to +968...`, and the queue entry changes to
   `sent`. Nothing is really sent in dry-run mode.

## Send real messages

You need an SMS provider account. The code uses Twilio's REST API (`sendSms` in `index.js`); another provider
only needs a different `sendSms` function. Check the provider's rules for Oman first: some countries require a
registered sender name, and trial accounts can usually only text verified numbers. Messages cost money.

Set these environment variables, then start with `DRY_RUN=0`.

In PowerShell:

```
$env:DRY_RUN = "0"
$env:TWILIO_ACCOUNT_SID = "AC..."
$env:TWILIO_AUTH_TOKEN = "..."
$env:TWILIO_FROM = "+1..."
npm start
```

## Safety limits

- Each account can receive at most `MAX_PER_DAY` messages per day (default 4); more are marked `rejected`.
- A message older than `MAX_AGE_MINUTES` (default 120) is marked `expired`, so old alerts are never sent late.
- A message is only sent if the owner's profile still has the same number and SMS alerts turned on.
- The Firestore rules only let the app queue a message addressed to the number in the sender's own profile.
- Each message goes through `pending → sending → sent / failed / rejected / expired`. Check the `smsQueue`
  collection in the Firebase console to see what happened to each one.
