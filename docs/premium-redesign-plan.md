# eLaundry Sewa: premium redesign plan

Written 23 Dec 2026 from the six reference boards: customer boards 1 to 3, partner boards 4 and 5, and the job status colours.
Each phase is ticked when it is done, with what was checked.

## Design system (applies to all three apps)

| Element | Spec | Where in code |
|---|---|---|
| Midnight navy | #101E38 | `midnight` in lib/ui.dart |
| Deep teal | #126D68 | `deepTeal` |
| Champagne gold | #E3C58A | `champagne` (gold gradient #E9D3A0 → #D9B26C) |
| Pearl white | #F3F6FA | page background `pageGrey` |
| Font | Plus Jakarta Sans | already bundled (`brandFont`) |
| Card radius | 18 to 24 | `glassCard()` |
| Button radius | 12 to 16 | theme |
| Screen padding | 16 | pages |
| Primary buttons | champagne gold gradient, navy words | FilledButton theme + `GoldButton` |
| Header | navy → teal gradient | `headerGradient` |
| Cards | frosted white glass, soft shadow, translucent border | `glassCard()` |
| Navigation | floating glass bottom bar | `PillNavBar` |
| Motion | subtle transitions, haptic tick on taps | `Pressable`, nav bar |

Job status colours, the same everywhere (customer order pills, partner job cards, timelines):

| Status | Colour | Order statuses |
|---|---|---|
| New job | blue #3B82F6 | Confirmed (not yet accepted) |
| Pickup pending | gold #C9913A | ForPickup |
| In cleaning | purple #8B5CF6 | PickedUp, Washing |
| Ready for collection | green #16A34A | Ready |
| Out for delivery | teal #0891B2 | InDelivery |
| Overdue / issue reported | red #DC2626 | past the promised time, or a problem is open |
| Done | grey-green | Completed |

Coins: the customer rate is **10 coins = ₹1** (the server default, admin can change it). The rewards card shows
"Worth ₹25.10 (10 coins = ₹1)", not "Worth up to ₹251", which board 1 shows by mistake.

## Screen audit

Customer (boards 1 to 3)

| Board screen | File | State before this work | To do |
|---|---|---|---|
| Home, top and scrolled | home.dart | matches board 1 (done in the last round) | palette only |
| Deals and prices | deals.dart | close | tabs with icons, palette |
| Nearby laundries | stores.dart | close | rating/distance row, palette |
| Coins and rewards | rewards.dart | close | correct "Worth ₹x (10 coins = ₹1)", earn list pictures |
| Laundry page | stores.dart | close | palette |
| Track order | track.dart / order_detail.dart | close | status colours |
| Account | customer_home.dart / account.dart | plain list | profile card with avatar, menu with icons, outlined Sign out |
| Notifications | notifications.dart | list without tabs | All / Orders / Offers tabs, pictures, unread dots |
| Coins history | rewards.dart | inside rewards | Earned / Redeemed totals, history list with icons |
| Saved addresses | account.dart | list + FAB | Default chip, Edit / Delete row, empty-state picture, gold Add address |
| My reports | report.dart / premium.dart | plain | premium card with three features and Upgrade button |
| Refer a friend | refer.dart | close | stats row (invites, joined, coins), numbered steps |
| Cart | cart.dart | plain | glass rows, steppers, summary, pickup / delivery rows, gold checkout |
| Empty cart | cart.dart | text only | basket picture, Find a laundry |
| My orders | customer_home.dart (_Orders) | one list | Active / Past tabs, stepper on active, Track / Reorder on past |
| Report a problem | problems.dart | close | chip grid with icons, garment picker |
| Order detail | order_detail.dart | close | palette, Report a problem outlined |
| Rate order sheet | order_detail.dart | close | three quality chips |
| Partner games / ad | friend_games.dart / rewards.dart | close | palette |
| Donate sheet | give_back.dart | close | numbered steps, gold Book a pickup |

Partner (boards 4 and 5)

| Board screen | File | State before | To do |
|---|---|---|---|
| Dashboard | dashboard.dart (LaundryDashboard) | utility look, promotions mixed in | financial hero (today's earnings + 3 KPIs), overdue alert, job pipeline, quick actions, wallet row; play and growth moved below |
| Jobs overview / growth | dashboard.dart | mixed | separate sections under operations |
| Wallet | vendor_wallet.dart | plain | balance card with earned / fees / withdrawn, gold Withdraw, payment methods, history |
| New jobs | servicer.dart | plain cards | status cards with picture, garments, pickup slot, gold Accept job |
| My jobs | servicer.dart | plain cards | Open / Finished tabs, status chips in the status colours, pickup / delivery lines |
| My shop | shop.dart | list | shop card with open toggle, services and prices card, categories, gold Add item |
| Walk-in order | counter.dart | long form | find customer, scan / add buttons, service segment, date and time, care chips, total bar |
| Job ready / detail / delivery | servicer.dart | plain | status chip, customer card, Print / Scan buttons, money summary, status timeline, big gold action |
| Notifications | notifications.dart | shared | tabs All / Orders / Alerts |
| Reported problems | problems.dart | plain | Open / Closed tabs, cards with issue photo, Resolve and close |
| Account | servicer.dart | plain | shop card with verified badge, menu rows, Sign out in red |
| Payout details | vendor_wallet.dart (PayoutScreen) | one form | Bank / UPI tabs, masked account number, gold Save |
| Find a piece | tags.dart | camera only | scanner frame, Enter code manually |
| Spin the wheel | rewards.dart (SpinScreen) | dark wheel | premium gold wheel |

Admin: shares the header, buttons, cards and status colours; no layout changes planned.

## Phases

1. [x] **Design system**: palette, header gradient, glass cards, gold primary buttons app-wide, status colours,
   glass bottom bar, haptics. Shared partner/admin header (`PartnerAppBar`).
2. [x] **Customer board 2**: account, notifications, coins history, addresses (with Edit), reports, refer, cart,
   empty cart, my orders, report a problem. Checked on the emulator (screenshots/redesign/phase2).
3. [x] **Customer boards 1 and 3 polish**: rewards value line (10 coins = ₹1), rate sheet with garment care, speed
   and service, donate sheet (picture, gold numbered steps, gold Book a pickup), deals tabs with an icon per service,
   laundry cards with a ★ rating (count) and km row. The ad and games pages use the new theme colours.
4. [x] **Partner board 4**: dashboard (financial hero, overdue alert, pipeline, quick actions, wallet row,
   promotions below), wallet, new jobs, my jobs. My shop and walk-in only have the new header so far.
5. [x] **Partner board 5**: partner header on every partner screen, notifications (gold Mark all read),
   reported problems (Open/Closed, cards with photo and "Respond within"), account (verified badge, wallet,
   payout, support, red Sign out), payout Bank/UPI tabs, find a piece (framed scanner, torch, Enter code
   manually), job detail with itemised earnings, a gold spin wheel (rim lights, logo hub, gold pointer), and a trip
   card on pickups and deliveries (address, Call, Directions in Google Maps, what to collect, the PIN, live share).
   On a cash delivery, the PIN dialog says "Collect ₹X" first.
6. [x] **Checks**: `flutter analyze` clean, 77 tests pass (dashboard, trip card and start-up tests added), partner
   screens on the emulator and in test renders (screenshots/redesign/partner).
7. [x] **Growth and advertising plan**: https://claude.ai/artifact/ANGhKCQbt35jfFLrfPWfRL

## Needs from you (nothing here blocks the work; defaults were used)

Updated 23 Dec 2026. Done since the first list: the Support row (set in the admin app's App settings), the three
ratings, the "How did you hear about us?" question with its admin report, AdMob ad units (admin app), and the
laundry fee and margin on cash orders (admin, Fees and margin; the fee wallet must be on).

- **Anthropic API key** for Find a piece and the price-list reader: the server stays in Demo mode until it has one.
  Create a key in the Claude Console, then on the server run
  `dotnet user-secrets set "Anthropic:ApiKey" "sk-ant-..."` and `dotnet user-secrets set "ClothesDetection:Provider" "Claude"`
  (in ELaundry.Web; the development settings say Demo, and the secret overrides that).
  A clothes scan costs about ₹2–3 on Opus 5.5, or under ₹0.10 on Haiku 5.5.
- **Scanner on a real phone**: once the key is set, try Find a piece on your phone (the emulator has no camera).
- **Real AdMob app IDs** before release. The ad units are set in the admin app, but the app ID is fixed when the app
  is built: for Android, `ADMOB_APP_ID=ca-app-pub-...~...` (or `--android-project-arg admobAppId=...`); for iPhone,
  `ios/Flutter/AdMob.xcconfig`. Both use Google's test ID until then.
- **iPhone**: the launch screen (logo with the name) and the AdMob setting are in place, but nothing has been built
  or tested on an iPhone. That needs a Mac with Xcode and an Apple developer account.
- **Laundry and profile photos**: the boards show real shop fronts and a customer photo. The app shows the shop's
  own photo when the laundry uploads one, and our storefront picture otherwise. Ask partners to upload a shop photo.
- **Bank account verification** ("Bank account verified" on the payout board) needs a penny-drop check, for
  example Razorpay Fund Account Validation, which needs your live Razorpay account with that product switched on.
  Until then the page says "Checked by our team before the first payout".
- **Problem response time** ("Respond within 3h 42m"): I used 24 hours from the report (`PROBLEM_RESPONSE_HOURS` to change it). Tell me if it should be different.
- **Business loans, staff payroll, own website** stay "Coming soon" until there is a partner for each.
- **Lucide icons**: the app uses Material rounded icons, which look very close. Adding the Lucide icon font is
  possible later if you want the exact set.
- **Money decisions** (details in the growth plan):
  - online orders lose about ₹7 each after Razorpay's 2% + GST, which the platform pays today;
  - 5 coins per ad (₹0.50) is more than an ad view earns (about ₹0.13–₹0.35).
- **Real AdMob ad units** for the rewarded and banner ads before release: enter them in the admin app's App settings.
