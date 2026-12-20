# Wizard Client

The customer app of Wizard, a retail system for shops with branches, warehouses and tills. Customers browse a branch's
products, fill a cart, sign in, choose pickup or delivery, pay online and see the invoice. It uses the Wizard backend
REST API.

Built with Flutter: web first, then Android (Linux for development). Arabic and English, right-to-left aware.

[![Watch the Wizard overview video](https://img.youtube.com/vi/MHzkpqlXWlg/maxresdefault.jpg)](https://youtu.be/MHzkpqlXWlg)

*The Wizard system in a video.*

## On a wide screen

![The shop on a wide screen: categories, product photos and the cart with its offers side by side](docs/screenshots/01-web-shop.png)

*Categories, products and the cart share one page, so adding a product never leaves the list.*

## On a phone

| Home | Cart |
|:---:|:---:|
| <img src="docs/screenshots/02-phone-home.png" width="230" alt="Home with the branch, search, order again and product cards"> | <img src="docs/screenshots/03-phone-cart.png" width="230" alt="Cart with offer discounts and the total fixed at the bottom"> |
| The branch and search on top, then the last order to add again. | Offers are shown on each line, and the total stays at the bottom. |

| Checkout | Invoice |
|:---:|:---:|
| <img src="docs/screenshots/04-phone-checkout.png" width="230" alt="Checkout with pickup or free delivery and the delivery address"> | <img src="docs/screenshots/05-phone-invoice.png" width="230" alt="Paid invoice with its items, discount and delivery address"> |
| Pickup at the branch or delivery to a saved address. | The paid invoice, ready to download or share. |

## What customers can do

**Without signing in**
- Browse and search a branch's public products, and see the cart priced by the server.
- Change language and appearance, read the shop's terms, privacy and FAQ pages, and contact support.

**Signed in** (username and password, or a phone number confirmed through Telegram)
- Use offers and coupons, and place orders for pickup or delivery.
- Buy a product by the piece or in a larger unit such as a box.
- Pay online: inside the app on phones, in the browser elsewhere.
- Download and share the invoice, see past orders and order the same things again.
- Edit the profile and picture, change the password, manage addresses and signed-in devices.

**On phones:** open the app with fingerprint, face or screen lock. On Android, a link to rate it in Google Play.

**Settings:** Arabic or English; light, dark or automatic appearance; the default way to receive an order; the branch.

## Layouts

| Window width | Layout |
|---|---|
| 1200 and wider | Site header, category list, products and the cart beside them |
| 900 to 1199 | The same, with the cart in a side drawer |
| 641 to 899 | Category chips instead of the list, cart drawer |
| 640 and narrower | Phone layout with Home, Browse, Cart and Orders tabs |

## Run

```bash
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:8082
flutter test
flutter analyze
```

## Configuration

| Setting | Web (`web/config.json`, read at start-up) | Other builds (`--dart-define`) |
|---|---|---|
| Server address | `apiBaseUrl` | `API_BASE_URL` |
| Company | `companyCode` | `COMPANY_CODE` |

Leave the company code empty on a single-company server. On a server with several companies, each deployment of the app
serves one company: set its code.

Android builds read a settings file from `config/` (git-ignored; copy a `*.example.json`) and run through
`scripts/build_release.sh <env>`. A release needs `android/key.properties` with Wizard's own signing key.

## Status

- Signed-out browsing needs a backend that allows it (`docs/anonymous-browsing.md` in the backend repository). Only
  branches marked public are shown.
- Payment is online only; there is no cash on delivery yet.
- Notifications, saved payment methods, data download and account deletion are listed in Settings but not available
  yet.
- The rating link works once the app is published in Google Play.
- The terms, privacy, FAQ and support entries work once the company has published them.
- Orders show whether they are paid. Preparation and delivery progress are not tracked yet.
- Products sold by weight cannot be ordered.
- In-store scan-and-pay ("shopping" mode) is in the code but cannot be reached.
