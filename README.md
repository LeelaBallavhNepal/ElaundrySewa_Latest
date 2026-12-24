# eLaundrySewa

- `ELaundry.Web`: website and server for the app
- `mobile/elaundry_sewa`: the app ([README](mobile/elaundry_sewa/README.md))

## Keys and passwords

Never put these in the code or in appsettings. On your own PC they are in .NET user secrets. Run these in `ELaundry.Web`:

```powershell
dotnet user-secrets list
dotnet user-secrets set "Razorpay:Secret" "the value"
```

On a server, set environment variables instead, with `__` in place of `:`.

| Name | Used for | If it is missing |
|---|---|---|
| `ConnectionStrings:DefaultConnection` | Database | Uses the local database in appsettings |
| `Razorpay:API_Key`, `Razorpay:Secret` | Website payments, laundry wallet top-ups and Route payouts. Use a pair from the same mode (both test or both live) | Payments fail, and the app says top-ups aren't ready |
| `EmailSettings:SmtpPassword` | Sending email | Emails fail |
| `Authentication:Google:ClientId`, `Authentication:Google:ClientSecret` | Sign in with Google | The Google button is hidden |
| `Seed:AdminPassword` | Creating the first admin (username `admin`) | No admin is created |
| `TestAccounts:0:Password`, `1`, `2` | Local test customer, laundry and admin | That test account is not created |
| `Razorpay:Mode` (in appsettings, not a secret) | Which keys this copy may use: `Test` takes only `rzp_test_` keys, `Live` only `rzp_live_`, empty either. Development is `Test` | Keys of the other kind are refused and the log says why |
| `ANTHROPIC_API_KEY` (environment variable) | Recognising clothes and reading price lists in photos | Photo scanning fails unless in demo mode |
| `Push:ProjectId`, `Push:ServiceAccountFile` or `Push:ServiceAccountJson` | Push notifications (Firebase): order updates and offers for customers, new orders and alerts for laundries, alerts for admins | No pushes; everything still shows in the app's notification centre |
| `Push:PublicBaseUrl` (not a secret) | The site's public https address, so offer pushes can carry a picture | Offer pushes go without a picture |
| `Flipkart:AffiliateId` | Your Flipkart affiliate tracking id (affid), added to every Flipkart link | Links still open Flipkart but earn nothing |
| `Flipkart:Token` | Flipkart affiliate API token, for live products, prices and deals of the day | Customers see categories ("Formal shoes") instead of live products |

### Razorpay test keys on your PC

Development uses Razorpay test mode only, so no real money moves. In the Razorpay Dashboard, switch to Test Mode and
open Account & Settings, then API Keys, to get a test Key Id (starts with `rzp_test_`) and its Key Secret.

In PowerShell, in the `ELaundry.Web` folder, type your own values in place of the dots:

```powershell
dotnet user-secrets set "Razorpay:API_Key" "rzp_test_..."
dotnet user-secrets set "Razorpay:Secret" "..."
dotnet user-secrets list
```

Or in Visual Studio, right-click the ELaundry.Web project, choose Manage User Secrets, and add these two lines to the
`secrets.json` that opens:

```json
{
  "Razorpay:API_Key": "rzp_test_...",
  "Razorpay:Secret": "..."
}
```

That file lives in your Windows profile (`%APPDATA%\Microsoft\UserSecrets\aspnet-ELaundry.Web-0E6DD6CE-2E08-490A-80AB-5C5E0DA3F2D5\secrets.json`),
not in this folder, so it never goes to GitHub. User secrets are only read when the site runs as Development.
When the site starts, its log says "Razorpay is on with test keys", or why Razorpay is off. In test mode, pay with
Razorpay's test cards or test UPI from Razorpay's own docs. A live key (`rzp_live_`) is refused in Development.

## Checks

Build `ELaundry.Web` first. All of these use only the local database.

- `node tests/run-all.mjs <admin email> <admin password> [name ...]`: runs every check below, or only the ones named, and
  lists which passed. The checks expect the laundries' fee wallet to be off; if it is on, this turns it off for the
  run and back on at the end. Run a check on its own only while the wallet is off.
- `node tests/website-orders.mjs`: website orders and payments. It starts its own copy of the site with a pretend Razorpay.
- `node tests/mobile-api-smoke.mjs <admin email> <admin password>`: the app's API, against the running server.
- `node tests/rewards-smoke.mjs <admin email> <admin password>`: coins, spinner, ads and offers, against the running server.
- `node tests/vendor-wallet.mjs <admin email> <admin password>`: the laundries' fee wallet, coins into the wallet, top-ups and Route payouts. It starts its own copy of the site with a pretend Razorpay.
- `node tests/prices-smoke.mjs <admin email> <admin password>`: price listing, best deals, game and discount offers, against the running server.

## Laundry fee wallet

App orders are paid to the laundry in cash, platform fee included. With the fee wallet on, the laundry pays that fee
from its prepaid wallet when it accepts an order (or takes one at its counter). With less than one fee in the wallet,
its shop is hidden from customers and it sees no new orders. A cancelled order gives the fee back. Orders paid online
already reached the platform, so they cost the wallet nothing.

- The admin turns the wallet on in the app: Fees, then "Laundry wallets, coins and payouts". It starts off, so turn it
  on only after telling laundries, and give them a starting balance there if you like.
- Laundries add money through a Razorpay payment link, or move coins from the wheel and ads into the wallet at the
  admin's rate (for example 100 coins = ₹1) up to a daily limit. Wallet money can't be withdrawn.

## Razorpay Route (orders paid online)

For website orders, the laundry's share is sent from the platform's Razorpay account to the laundry's linked
account when the order is delivered; the platform keeps its fee and margin. Before turning it on:

1. Ask Razorpay to turn on Route for the account (Dashboard, Route), and finish their checks.
2. Create a linked account for each laundry in Razorpay with its bank details, and save its `acc_...` id for that
   laundry in the app (Laundry wallets, Laundries).
3. Set `Razorpay:Route:Enabled` to `true` on the server. Shares of orders delivered before that are sent then.

Try it with test keys first: Route works in Razorpay's test mode with test linked accounts.

## Shopping picks, friends' games and ads

The customer home page suggests things to buy on Flipkart that go with the clothes a customer sends for washing
("Complete the look"), outfit combos and deals. Matching happens on this server: Flipkart only receives fixed search
words, never a customer or their orders. Every row is marked "Sponsored · Flipkart". The admin turns each part on or
off in the app: Admin, then the shopping bag button, "Shopping picks and ads".

- **Flipkart:** put your tracking id and token in user secrets (`Flipkart:AffiliateId`, `Flipkart:Token`). Links
  become `dl.flipkart.com/dl/...` deep links with your affid, which Flipkart needs to track orders in its app.
  Flipkart's rules: no coins or other rewards for using the links, show prices only as Flipkart serves them, don't
  change product pictures or text, and don't buy through your own links (or let friends and family do so).
- **Friends' games:** Gautam Sharma's eight iPhone games are added under Offers as game links with their App Store
  icons. Each shows one at a time where it fits: on an order while the customer waits (pickup, washing or delivery,
  set in each game's "When to show it"), one game of the day on the home page, and a list on the coins page. Each is
  marked "Partner" and can be closed. Add, change or remove games under Offers and ads.
- **Website ads (AdSense):** after AdSense approves the site, set `AdSense:Client` (`ca-pub-...`) and
  `AdSense:HomeSlot` (the ad unit's number) in appsettings or environment variables. One ad shows on the home page,
  never on order or payment pages, and the site serves `/ads.txt`.
- **App ads (AdMob):** build the app with `--dart-define=ADMOB_BANNER_ID=<banner unit>` (or `test`), replace the
  test app ids in `AndroidManifest.xml` and `Info.plist` with your AdMob app id, and set `AdMob:PublisherId`
  (`pub-...`) so the site serves `/app-ads.txt`. Turn on Google's consent message in AdMob, under Privacy & messaging;
  the app shows it where the law needs it and offers "Ad privacy choices" on the account page.
