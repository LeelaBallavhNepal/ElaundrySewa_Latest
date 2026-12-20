# eLaundrySewa mobile app

One Flutter app for customers, servicers (laundry partners and riders) and admins. The role of the signed-in account decides what it shows.

- **Customer:** choose a laundry, scan clothes with its prices, check the list, cart by category, address, pickup and delivery times, care preferences, instructions, tracking, cancel.
- **Servicer (laundry):** accept or decline jobs, pickup, clean, ready, deliver with the customer's PIN. An admin has to approve the account first.
  - **My shop:** name, logo, area, open or closed, and its own services, categories and prices. A new shop starts closed, with a copy of the standard price list.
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

## Emails

Invoices are sent with the `EmailSettings` of the server. Mail to `.test` addresses is never sent: it is saved in `elaundry-test-mail` in the temp folder.

## Home page, deals and ads

- **Services and prices:** the service tiles, "From ₹" prices, the Deals tab and best deals come from `GET /api/mobile/prices`, worked out from every open laundry's price list. A best deal is a laundry's price at least 15% below the others' average for the same item.
- **Picked for you:** the server orders affiliate products by what the customer has had washed. The app then puts first the products whose "Goes with these clothes" words match what the customer scanned, added to the cart or searched for. That activity stays on the phone only (`activity.dart`).
- **Offers and ads (admin):** the megaphone button on the admin's screens opens Offers and ads. Banners can be a tip, special, festive (the big picture at the top) or a discount. Apps can be marked as games, which show under "Play and earn coins".
- **Watch and earn with AdMob:** build with `--dart-define=ADMOB_REWARDED_ID=<your rewarded ad unit>` (or `ADMOB_REWARDED_ID=test` for Google's test ads), and set `"Ads": { "Network": true }` on the server so it doesn't need the admin's own ads. Before release, replace Google's test app IDs in `android/app/src/main/AndroidManifest.xml` and `ios/Runner/Info.plist` with your AdMob app IDs. Without these, the admin's own ads are used as before.
- **Premium page:** benefits are listed in `premiumBenefits` in `lib/screens/premium.dart`. List only what Premium really does.

## Checks

- App: `flutter analyze` and `flutter test`
- Server API, against a running local server: `node tests/mobile-api-smoke.mjs <adminEmail> <adminPassword>` from the repository root

## iPhone (Codemagic and TestFlight)

`codemagic.yaml` in the repository root builds the app and uploads it to TestFlight. You need a server with an `https://` address; an iPhone can't reach `localhost` on your PC.

1. Join the [Apple Developer Program](https://developer.apple.com/programs/).
2. In the Apple developer account, register the bundle ID `com.elaundrysewa.elaundrySewa`.
3. In App Store Connect, create the app eLaundrySewa with that bundle ID. Under Users and Access > Integrations, create an API key with App Manager access.
4. In [Codemagic](https://codemagic.io), connect the repository. Add the API key as an App Store Connect integration named `codemagic`.
5. In Codemagic's code signing settings, create an Apple Distribution certificate and fetch an App Store profile for the bundle ID.
6. Add the variable `API_BASE_URL` to a group named `elaundrysewa`, then start the workflow "iPhone app to TestFlight".
7. In App Store Connect > TestFlight, add yourself as an internal tester. Install the TestFlight app on the iPhone and open the invitation.
