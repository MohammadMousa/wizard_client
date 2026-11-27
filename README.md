# Wizard Client

The customer app of Wizard, a retail system for shops with branches, warehouses and tills. Customers browse a branch's
products, fill a cart, sign in, choose pickup or delivery, pay online and see the invoice. It uses the Wizard backend
REST API.

Built with Flutter: web first, then Android (Linux for development). Arabic and English, right-to-left aware.

![The shop on a wide screen: categories, products and the cart side by side](docs/screenshots/web-shop.png)

*On a wide screen, categories, products and the cart share one page, so adding a product never leaves the list.*

## On a phone

| Home | Cart |
|:---:|:---:|
| <img src="docs/screenshots/mobile-home.png" width="300" alt="Home with the branch, search, product cards and the cart bar"> | <img src="docs/screenshots/mobile-cart.png" width="300" alt="Cart with its summary fixed at the bottom"> |
| The branch and search on top. **Add** turns into a stepper, and a cart bar shows the total. | The summary stays at the bottom while the products scroll. |

| Checkout | Invoice |
|:---:|:---:|
| <img src="docs/screenshots/mobile-checkout.png" width="300" alt="Checkout with pickup or free delivery"> | <img src="docs/screenshots/mobile-invoice.png" width="300" alt="Unpaid invoice with the payment methods"> |
| Pickup at the branch or delivery to a saved address. | The order's invoice, with the online payment methods the shop offers. |

## What customers can do

- **Without signing in:** browse and search a branch's public products, and see the cart priced by the server.
- **Signed in:** use coupons, place orders for pickup or delivery, pay in the browser, download the invoice, see their
  orders and order the same things again.
- Switch between Arabic and English. The wide layout also has a dark theme.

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
- Only online browser payments are offered; there is no cash on delivery yet.
- Orders show whether they are paid. Preparation and delivery progress are not tracked yet.
- Products sold by weight cannot be ordered.
- In-store scan-and-pay ("shopping" mode) is in the code but cannot be reached.
