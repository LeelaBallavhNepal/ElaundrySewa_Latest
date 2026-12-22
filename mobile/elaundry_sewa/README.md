# eLaundrySewa mobile app

One Flutter app for customers, servicers (laundry partners and riders) and admins. The role of the signed-in account decides what it shows.

- **Customer:** choose a laundry, scan clothes with its prices, check the list, cart by category with a picture on each line (the scan photo or one taken for the line), address, pickup now (within about an hour) or a pickup time, delivery time, care preferences, instructions, tracking, cancel.
  - **Live cart:** a "View cart" pill floats above the menu as soon as something is in the cart, with pictures of the clothes, the count and the total. It updates as items are added or taken out.
  - **Live tracking:** the order page shows the arrival time, the six stages, the rider on a map during pickup and delivery trips, a call button and the delivery PIN. It asks the server every 5 seconds while the rider is moving. The customer can share their location once for a pickup, so the rider finds them and the arrival time is closer.
  - **Notifications:** a bell on the home page opens the notification centre (orders and offers, unread count, mark all read) and the switches for order updates and offers.
- **Servicer (laundry):** accept or decline jobs, pickup, clean, ready, deliver with the customer's PIN. An admin has to approve the account first.
  - **New orders:** the New tab gets a badge and a message while the app is open (it asks the server every 20 seconds), and the phone gets a push notification when the app is closed, once Firebase is set up (below).
  - **My shop:** name, logo, area, open or closed, and its own services, categories and prices. A new shop starts closed, with a copy of the standard price list. Prices can also be read from a photo of a price board or of clothes: the laundry checks every line before anything is saved.
  - **Walk-in orders:** taken at the counter for a customer found by email or phone number. The customer gets an invoice with their username and, if they have no password yet, a link to create one (one use, 7 days). Without an email, the laundry shares the invoice itself.
  - **QR tags:** one label per piece, printed on A4 and scanned with the phone camera at every step. The next step asks for confirmation while pieces are missing.
- **Admin:** reports, clients (approve laundries, block customers, Premium, a laundry's own margin), platform fee, delivery fee and the optional margin.
- **Premium clients** (customers or laundries, switched on by an admin) see reports about their own orders.

The margin is a percentage of the clothes amount that the platform keeps from the laundry; the customer's price doesn't change. Fees are fixed on an order when it is placed, and the margin when a laundry accepts it.

App orders go to the laundry the customer chose. Orders from the website have no laundry and can be accepted by any approved one.

## Run locally

1. Start the server from the repository root: `dotnet run --project ELaundry.Web --launch-profile ELaundry.Web`
2. Let the emulator or a USB phone reach it: `adb reverse tcp:5176 tcp:5176`
3. From this folder: `flutter run`

Other servers: `flutter run --dart-define=API_BASE_URL=https://your-server`. Release builds need https.

## Clothes detection

`ClothesDetection:Provider` in the server's appsettings:

- `Demo` (Development): returns fixed sample items and does not look at the photo. The app says so.
- `Claude` (everywhere else): sends the photo and your price list to the Claude API. Set `ANTHROPIC_API_KEY` in the server's environment. Never put the key in the app or in appsettings.

To try real detection locally, set `ANTHROPIC_API_KEY` and `ClothesDetection__Provider=Claude` before starting the server.

Photos are sent for recognition and are not saved by this server. `ScansPerHour` limits each account, because every scan costs money.

Photos of price lists use the same provider and limit. Cart pictures stay on the customer's phone and are not uploaded.

## Push notifications (Firebase)

Every order update, offer and alert is saved in the app's notification centre, with or without Firebase. Firebase adds the phone pushes:

- **Customers:** a short, playful push at each step (accepted, rider on the way, picked up, cleaning, ready, out for delivery, delivered) and at most one offer a day, if they keep offers on. The delivery PIN is never put in a push, because the lock screen shows it to anyone.
- **Laundries:** new orders, a customer cancelling, a new rating, and the fee wallet running low.
- **Admins:** a new laundry waiting for approval. Admins send offer pushes from Offers and ads > Send push, with a preview, a test to their own phone, and the old price struck out.

Without these settings everything works, and people see their notifications when they open the app.

1. In the [Firebase console](https://console.firebase.google.com), create a project and add two apps: Android with package `com.elaundrysewa.elaundry_sewa`, and iOS with bundle ID `com.elaundrysewa.elaundrySewa`. You don't need to add the downloaded config files to the code.
2. Server: in Project settings > Service accounts, generate a private key (a JSON file). Keep it secret. Then set `Push:ProjectId` to the project id, and `Push:ServiceAccountFile` to the file's path (or `Push:ServiceAccountJson` to its contents) as user secrets or environment variables (`Push__ProjectId`, ...).
3. App: build with the values from Project settings > General:
   ```
   flutter build apk --dart-define=API_BASE_URL=https://your-server \
     --dart-define=FIREBASE_API_KEY=... --dart-define=FIREBASE_SENDER_ID=... --dart-define=FIREBASE_PROJECT_ID=... \
     --dart-define=FIREBASE_ANDROID_APP_ID=... --dart-define=FIREBASE_IOS_APP_ID=...
   ```
   For Codemagic, add these variables to the `elaundrysewa` group and to the build command in `codemagic.yaml`.
4. iPhone only: in the Apple developer account, create an APNs key (Keys > Apple Push Notifications service) and upload it in Firebase under Project settings > Cloud Messaging. Turn on Push Notifications for the bundle ID, then in Xcode add the Push Notifications capability to Runner, and fetch a new App Store profile in Codemagic.

5. Pictures in offer pushes: set `Push:PublicBaseUrl` on the server to the site's public https address (like `https://elaundrysewa.com`). Android shows the picture by itself. iPhone needs a Notification Service Extension in Xcode to show it; without one, the push shows without the picture.

A new-order push says which order it is, how many pieces, the pickup time and the city. It never includes the customer's name, phone or address.

## Maps for live tracking

The map uses OpenStreetMap pictures by default, which is fine for testing. OpenStreetMap's own servers aren't meant for apps with many users, so before release use a map tile service with your own key (for example MapTiler, Stadia Maps or Thunderforest) and build with:

```
--dart-define=MAP_TILE_URL=https://.../{z}/{x}/{y}.png?key=YOUR_KEY --dart-define=MAP_ATTRIBUTION="© MapTiler © OpenStreetMap contributors"
```

Keep the key out of the code: add it as a Codemagic variable. The rider's place is sent only while the rider has tapped "I'm on my way" or "Share" on a pickup or delivery, and only while the app is open; the server refuses it at any other time and wipes it when the trip ends.

## Emails

Invoices are sent with the `EmailSettings` of the server. Mail to `.test` addresses is never sent: it is saved in `elaundry-test-mail` in the temp folder.

## Home page, deals and ads

- **Services and prices:** the service tiles, "From ₹" prices, the Deals tab and best deals come from `GET /api/mobile/prices`, worked out from every open laundry's price list. A best deal is a laundry's price at least 15% below the others' average for the same item.
- **Picked for you:** the server orders affiliate products by what the customer has had washed. The app then puts first the products whose "Goes with these clothes" words match what the customer scanned, added to the cart or searched for. That activity stays on the phone only (`activity.dart`).
- **Offers and ads (admin):** the megaphone button on the admin's screens opens Offers and ads. Banners can be a tip, special, festive (the big picture at the top) or a discount. Apps can be marked as games, which show under "Play and earn coins".
- **Watch and earn with AdMob:** build with `--dart-define=ADMOB_REWARDED_ID=<your rewarded ad unit>` (or `ADMOB_REWARDED_ID=test` for Google's test ads), and set `"Ads": { "Network": true }` on the server so it doesn't need the admin's own ads. Before release, replace Google's test app IDs in `android/app/src/main/AndroidManifest.xml` and `ios/Runner/Info.plist` with your AdMob app IDs. Without these, the admin's own ads are used as before.
- **Banner ad with AdMob:** build with `--dart-define=ADMOB_BANNER_ID=<your banner ad unit>` (or `ADMOB_BANNER_ID=test`). One banner shows on the home page when the admin has app ads on, never in the cart or at checkout. Both ad kinds ask for consent first where the law needs it (Google's message from AdMob's Privacy & messaging).
- **Premium page:** benefits are listed in `premiumBenefits` in `lib/screens/premium.dart`. List only what Premium really does.

## Checks

- App: `flutter analyze` and `flutter test`
- Server API, against a running local server: `node tests/mobile-api-smoke.mjs <adminEmail> <adminPassword>` from the repository root
- After pulling this change, update the database: `dotnet ef database update` in `ELaundry.Web` (it adds the phones table and the book-now flag)

## iPhone (Codemagic and TestFlight)

`codemagic.yaml` in the repository root builds the app and uploads it to TestFlight. You need a server with an `https://` address; an iPhone can't reach `localhost` on your PC.

1. Join the [Apple Developer Program](https://developer.apple.com/programs/).
2. In the Apple developer account, register the bundle ID `com.elaundrysewa.elaundrySewa`.
3. In App Store Connect, create the app eLaundrySewa with that bundle ID. Under Users and Access > Integrations, create an API key with App Manager access.
4. In [Codemagic](https://codemagic.io), connect the repository. Add the API key as an App Store Connect integration named `codemagic`.
5. In Codemagic's code signing settings, create an Apple Distribution certificate and fetch an App Store profile for the bundle ID.
6. Add the variable `API_BASE_URL` to a group named `elaundrysewa`, then start the workflow "iPhone app to TestFlight".
7. In App Store Connect > TestFlight, add yourself as an internal tester. Install the TestFlight app on the iPhone and open the invitation.
