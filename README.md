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
| `Razorpay:API_Key`, `Razorpay:Secret` | Website payments. Use a pair from the same mode (both test or both live) | Payments fail |
| `EmailSettings:SmtpPassword` | Sending email | Emails fail |
| `Authentication:Google:ClientId`, `Authentication:Google:ClientSecret` | Sign in with Google | The Google button is hidden |
| `Seed:AdminPassword` | Creating the first admin (username `admin`) | No admin is created |
| `TestAccounts:0:Password`, `1`, `2` | Local test customer, laundry and admin | That test account is not created |
| `ANTHROPIC_API_KEY` (environment variable) | Recognising clothes and reading price lists in photos | Photo scanning fails unless in demo mode |
| `Push:ProjectId`, `Push:ServiceAccountFile` or `Push:ServiceAccountJson` | Push notifications to laundries for new orders (Firebase) | No pushes; laundries see new orders while the app is open |

## Checks

Build `ELaundry.Web` first. All of these use only the local database.

- `node tests/website-orders.mjs`: website orders and payments. It starts its own copy of the site with a pretend Razorpay.
- `node tests/mobile-api-smoke.mjs <admin email> <admin password>`: the app's API, against the running server.
- `node tests/prices-smoke.mjs <admin email> <admin password>`: price listing, best deals, game and discount offers, against the running server.
