# Wasla API

Base URL (local): `http://localhost:3000/api`

All requests and responses are JSON. Send `Content-Type: application/json`.

## Errors

Every error has the same shape:

```json
{ "error": { "code": "EMAIL_TAKEN", "message": "This email is already registered" } }
```

Use `code` to decide what to show the user. `message` is only for developers.
Input errors also have `field`, for example `{ "code": "INVALID_INPUT", "field": "phone", ... }`.

## Logged in requests

Send the access token in the header:

```
Authorization: Bearer <accessToken>
```

The access token lasts 15 minutes. When a request returns `401` with `TOKEN_EXPIRED`, call `/auth/refresh` with the refresh token, save the new tokens, and send the request again.
If refresh returns `SESSION_ENDED`, go to the login screen.

## Sign up

### POST /auth/register

```json
{
  "fullName": "Mona Adel",
  "email": "mona@example.com",
  "phone": "+201001234567",
  "password": "secret123",
  "role": "customer",
  "language": "ar",
  "acceptPolicies": true
}
```

- `role` is `customer` or `driver`.
- `phone` must start with the country code (`+20...`).
- `password` is at least 8 characters.
- `language` is `ar` or `en` (default `ar`). Emails are sent in this language.

Returns `201` with `user`. A 6 digit code is sent to the email. Go to the code screen.

Errors: `INVALID_INPUT`, `POLICIES_NOT_ACCEPTED`, `EMAIL_TAKEN`, `EMAIL_FAILED`, `TOO_MANY_REQUESTS`

### POST /auth/verify-email

```json
{ "email": "mona@example.com", "code": "123456" }
```

Returns the same response as login (the user is logged in).

Errors: `WRONG_CODE`, `CODE_EXPIRED`, `TOO_MANY_ATTEMPTS`

The code lasts 10 minutes. After 5 wrong tries the user must ask for a new code.

### POST /auth/resend-code

```json
{ "email": "mona@example.com" }
```

Errors: `CODE_RECENTLY_SENT` (has `retryAfter` in seconds), `ALREADY_VERIFIED`, `ACCOUNT_NOT_FOUND`, `EMAIL_FAILED`, `TOO_MANY_REQUESTS`

## Login

### POST /auth/login

```json
{ "email": "mona@example.com", "password": "secret123" }
```

Returns:

```json
{
  "accessToken": "...",
  "refreshToken": "...",
  "expiresIn": 900,
  "user": {
    "id": "12",
    "fullName": "Mona Adel",
    "email": "mona@example.com",
    "phone": "+201001234567",
    "language": "ar",
    "emailVerified": true,
    "roles": ["customer"],
    "needsPolicyAcceptance": false
  }
}
```

Save both tokens on the device. `id` is a string.

Errors: `WRONG_EMAIL_OR_PASSWORD`, `EMAIL_NOT_VERIFIED` (call `/auth/resend-code` and go to the code screen), `ACCOUNT_SUSPENDED`, `TOO_MANY_REQUESTS`

Each app should check `roles`: the driver app needs `driver`, the admin panel needs `admin`.

### POST /auth/refresh

```json
{ "refreshToken": "..." }
```

Returns new `accessToken`, `refreshToken` and `expiresIn`. The old refresh token stops working, so save the new one.

Errors: `SESSION_ENDED`

### POST /auth/logout

```json
{ "refreshToken": "..." }
```

Returns `204`. Delete the tokens from the device. Send `fcmToken` too (optional) to stop the notifications on this phone.

## Forgot password

### POST /auth/forgot-password

```json
{ "email": "mona@example.com" }
```

Always returns `200`, even if the email is not registered. If it is, a code is sent.

Errors: `CODE_RECENTLY_SENT`, `EMAIL_FAILED`, `TOO_MANY_REQUESTS`

### POST /auth/reset-password

```json
{ "email": "mona@example.com", "code": "123456", "newPassword": "newsecret1" }
```

Returns `200`. The user is logged out from all devices and must log in with the new password.

Errors: `WRONG_CODE`, `CODE_EXPIRED`, `TOO_MANY_ATTEMPTS`, `INVALID_INPUT`

## Current user

### GET /me (logged in)

Returns `{ "user": { ... } }`, same as login.

If `needsPolicyAcceptance` is `true`, show the terms screen and call `/me/accept-policies`.

### POST /me/accept-policies (logged in)

Returns `{ "user": { ... } }`.

### GET /policies

Returns the latest terms and privacy policy:

```json
{ "policies": [ { "type": "terms", "version": 1, "contentAr": "...", "contentEn": "...", "publishedAt": "..." } ] }
```

## Catalog

### GET /catalog

No login needed. Returns the lists the apps show, only the active items:

```json
{
  "cargoCategories": [
    {
      "id": "1", "code": "furniture", "nameAr": "أثاث", "nameEn": "Furniture", "sortOrder": 1, "isActive": true,
      "sizes": [ { "id": "4", "categoryId": "1", "code": "few_items", "nameAr": "قطع قليلة", "nameEn": "A few items", "approxVolumeM3": 2, "sortOrder": 1, "isActive": true } ]
    }
  ],
  "vehicleTypes": [
    {
      "id": "2", "code": "quarter_truck", "nameAr": "ربع نقل", "nameEn": "Quarter Truck",
      "maxPayloadKg": 1500, "cargoVolumeM3": 6, "bedLengthM": 2.5, "bedWidthM": 1.6, "bedHeightM": 1.5,
      "suitableForAr": "...", "suitableForEn": "A room or a small flat",
      "baseFare": "300.00", "perKmRate": "15.00", "helperFee": "150.00",
      "minLicenseCategory": "professional_3", "isActive": true
    }
  ],
  "cities": [ { "id": "1", "code": "cairo", "nameAr": "القاهرة", "nameEn": "Cairo", "isActive": true, "zones": [] } ],
  "reviewTags": [ { "id": "1", "code": "professional", "nameAr": "محترف", "nameEn": "Professional", "sentiment": "positive", "direction": "customer_to_driver", "isActive": true } ],
  "settings": {
    "commissionRate": 0.15, "cancellationFee": "50.00", "groupDiscountPct": 0.05, "maxGroupStops": 5,
    "minScheduleLeadMinutes": 30, "companyInstapayHandle": "wasla@instapay", "companyBankName": null, "companyBankAccount": null,
    "minTopupAmount": "50.00", "maxTopupAmount": "10000.00", "minDriverAge": 21, "driverPayoutWeekday": 0,
    "disputeWindowDays": 3
  }
}
```

- Show `nameAr` or `nameEn` depending on the app language.
- Prices are text with 2 decimals (`"300.00"`), like the ids. Sizes and rates are numbers.
- A category can have no sizes. Size is optional when making a shipment.
- `sentiment` is `positive` or `negative`. `direction` is `customer_to_driver` (customer rates the driver) or `driver_to_customer`.
- `driverPayoutWeekday`: 0 is Sunday.
- Load it when the app opens. The list can change from the admin panel, so do not hard code it.

### GET /catalog/zone?lat=30.05&lng=31.33

No login needed. Returns the service zone of a point on the map, or `null` if we do not cover it yet:

```json
{ "zone": { "id": "3", "cityId": "1", "code": "nasr_city", "nameAr": "مدينة نصر", "nameEn": "Nasr City", "isActive": true } }
```

If the point is inside two zones, the smaller one is returned.

Errors: `INVALID_INPUT` (`lat` from -90 to 90, `lng` from -180 to 180)

## Driver application

Everything under `/driver` needs a driver account (`role: "driver"` at sign up). Others get `403` with `ROLE_REQUIRED`.

The steps: personal information, 5 photos, a vehicle with 6 photos, a payout account, then send for review. They can be done in any order after the personal information.

Every request below returns the whole application, so the app can redraw the screens from one shape:

```json
{
  "application": {
    "status": "draft",
    "submittedAt": null, "reviewedAt": null, "rejectionReason": null,
    "profile": { "cityId": "1", "dateOfBirth": "1995-05-14", "nationalIdLast4": "1234", "maxHelpers": 2, "activeVehicleId": null },
    "documents": [
      { "id": "7", "type": "driving_license_front", "status": "pending", "licenseCategory": "professional_3",
        "expiresOn": null, "rejectionCode": null, "rejectionReason": null, "uploadedAt": "...", "reviewedAt": null,
        "url": "https://..." }
    ],
    "vehicles": [
      { "id": "3", "vehicleTypeId": "2", "plateNumber": "ABC 123", "make": "Suzuki", "model": "Carry",
        "manufactureYear": 2018, "color": "White", "maxPayloadKg": 1500, "status": "pending_review", "documents": [ ] }
    ],
    "payoutAccount": { "id": "4", "method": "wallet", "holderName": "...", "bankName": "Vodafone Cash", "accountLast4": "4567", "status": "pending", "rejectionCode": null, "rejectionReason": null, "createdAt": "..." },
    "missing": ["vehicle_documents", "payout_account"]
  }
}
```

- `status`: `not_started` (no personal information yet), `draft`, `pending` (sent, waiting for the admin), `approved`, `rejected` (final, the driver cannot apply again).
- A document `status` is `pending`, `approved` or `rejected`. A rejected document has `rejectionCode` (`blurry`, `expiry_unreadable`, `expired`, `name_mismatch`, `wrong_document`, `other`) and `rejectionReason`. The driver uploads a new photo of the same type, the application stays `pending`.
- `url` opens the photo for 1 hour. Load the application again to get new links.
- `missing` (only in `draft`) is what is left before sending: the document types, `profile`, `vehicle_documents` (a vehicle with its 6 photos), `payout_account`, `accepted_terms`, `min_age`, `active_city`, `national_id`, `license_too_low` (the license category is lower than the vehicle type needs).
- `expiresOn` is written by the admin from the photo, the driver does not send it.

### GET /driver/application

### PUT /driver/profile

```json
{ "cityId": "1", "dateOfBirth": "1995-05-14", "nationalId": "29505140101234", "maxHelpers": 2 }
```

- The first time all fields are needed except `maxHelpers` (0 to 20, how many workers the driver can bring). After that send only what changes.
- `nationalId` is the 14 digits of the Egyptian national ID. Arabic digits are fine. `dateOfBirth` must match it, so send the two together.
- The driver must be at least `minDriverAge` (from `GET /catalog`).
- The national ID is never returned, only `nationalIdLast4`.

Errors: `INVALID_INPUT`, `NATIONAL_ID_TAKEN`, `APPLICATION_LOCKED` (only a `draft` can change)

### PUT /driver/documents/:type

`type` is `profile_photo`, `national_id_front`, `national_id_back`, `driving_license_front` or `driving_license_back`.

The body is the photo itself (not JSON), with `Content-Type: image/jpeg`, `image/png` or `image/webp`, at most 5 MB. For the license front add the category: `PUT /driver/documents/driving_license_front?licenseCategory=professional_3` (`private`, `professional_3`, `professional_2`, `professional_1`).

In Flutter: `http.put(uri, headers: {'Authorization': 'Bearer $token', 'Content-Type': 'image/jpeg'}, body: await file.readAsBytes())`. Use `imageQuality` in `image_picker` to keep the photo small.

A new photo of the same type replaces the old one. Returns `201`.

Errors: `PROFILE_REQUIRED` (save the personal information first), `INVALID_IMAGE`, `UNSUPPORTED_IMAGE`, `TOO_LARGE`, `STORAGE_FAILED` (try again), `APPLICATION_LOCKED` (rejected application)

### POST /driver/vehicles

```json
{ "vehicleTypeId": "2", "plateNumber": "ABC 123", "make": "Suzuki", "model": "Carry", "manufactureYear": 2018, "color": "White" }
```

`vehicleTypeId` comes from `GET /catalog`. The max payload is taken from the vehicle type. Returns `201`.

Errors: `INVALID_INPUT`, `PLATE_TAKEN`, `PROFILE_REQUIRED`, `APPLICATION_LOCKED` (while `pending`)

### PATCH /driver/vehicles/:id

Same fields, only what changes. Only before the application is sent.

Errors: `VEHICLE_LOCKED`, `APPLICATION_LOCKED`, `NOT_FOUND`

### PUT /driver/vehicles/:id/documents/:type

Same as the driver photos. `type` is `vehicle_license_front`, `vehicle_license_back`, `vehicle_photo_front`, `vehicle_photo_side`, `vehicle_photo_rear` or `vehicle_photo_cargo`.

### POST /driver/application/submit

```json
{ "confirm": true }
```

`confirm` is the "these documents are mine" checkbox. Returns the application with `status: "pending"`.

Errors: `APPLICATION_INCOMPLETE` (has `missing`, same list as above), `INVALID_INPUT` (`confirm`), `APPLICATION_LOCKED`

## Driver status

For an approved driver: going online and sending the location. Everything here returns `{ "status": { ... } }`:

```json
{
  "status": {
    "online": true, "onlineSince": "...", "canGoOnline": true, "blockers": [],
    "vehicle": { "id": "4", "vehicleTypeId": "2", "plateNumber": "ABC 123", "make": "Suzuki", "model": "Carry", "color": "White" },
    "location": { "lat": 30.0561, "lng": 31.3301, "updatedAt": "..." },
    "balance": "0.00", "debtLimit": "1000.00"
  }
}
```

- `blockers` is why the driver cannot go online: `not_approved`, `no_active_vehicle`, `vehicle_not_active`, `policies_not_accepted`, `license_expired`, `license_too_low`, `vehicle_license_expired`, `debt_over_limit`. Empty means `canGoOnline` is true.
- `vehicle` is the vehicle the driver works with now. `location` is the last one sent, or null.
- `balance` is the driver wallet. It is negative when the driver owes the platform, and `debt_over_limit` means it passed `debtLimit`.

### GET /driver/status

Call it when the home screen opens.

### POST /driver/online

```json
{ "lat": 30.0561, "lng": 31.3301 }
```

The location is needed. Errors (`409`): the first blocker in capital letters, for example `NOT_APPROVED` or `POLICIES_NOT_ACCEPTED`. `DEBT_OVER_LIMIT` has `balance` and `debtLimit`. Also `INVALID_INPUT`.

### POST /driver/offline

No body.

### POST /driver/location

```json
{ "lat": 30.0561, "lng": 31.3301, "accuracyM": 12.5 }
```

Send it every 30 seconds while the driver is online, and every 10 seconds during a trip (from `start` until `deliver`). During a trip every location is saved for the customer's tracking. `accuracyM` is the GPS accuracy in meters, optional. A driver who sends nothing for `autoOfflineAfterSeconds` (15 minutes) is set offline by the server.

Errors: `NOT_ONLINE` (the driver is offline now, show the home screen as offline), `INVALID_INPUT`

## Driver requests

A request is a shipment offered to the driver. The app asks for the list every few seconds while the driver is online, there is no push yet.

### GET /driver/offers

Call it every 5 seconds on the requests screen. Returns `{ "offers": [ ... ] }`, nearest pickup first:

```json
{
  "id": "41", "sentAt": "...", "expiresAt": "...", "secondsLeft": 24, "distanceToPickupM": 3120,
  "testMode": false,
  "customerName": "Mona Ali", "customerRating": { "average": 4.8, "count": 12 },
  "photos": [{ "id": "18", "url": "https://..." }],
  "shipmentId": "12", "cargoCategoryId": "1", "sizeOptionId": "3", "cargoDescription": "A sofa and 2 chairs",
  "itemCount": 3, "isFragile": false, "weightKg": 120, "helpersCount": 1,
  "pickup": { "address": "...", "lat": 30.0444, "lng": 31.2357, "notes": "3rd floor" },
  "dropoff": { "address": "...", "lat": 30.0131, "lng": 31.2089, "notes": null },
  "pickupType": "now", "pickupWindowStart": "...", "pickupWindowEnd": "...",
  "routeDistanceM": 12012, "routeDurationS": 1730,
  "paymentMethod": "cash", "farePaidBy": "sender",
  "fareAmount": "630.18", "commissionAmount": "94.53", "driverEarning": "535.65", "cashToCollect": "630.18"
}
```

- The search starts at 5 km from the pickup and grows by 5 km up to `dispatchRadiusM` (10 km). It grows when no request is waiting for an answer for 3 seconds, so the nearest drivers get it first.
- A driver gets a request when he is online, within that distance, his vehicle is the type the customer chose, it can carry the weight, and he can bring the helpers.
- `testMode` is true only when the server runs with `DISPATCH_TEST_MODE=true`. Then distance, vehicle type, weight and helpers are not checked. It is for testing only.
- `secondsLeft` is for the countdown. When it ends the request is closed, and while the shipment still needs a driver it comes back in the list with a new `id`. A declined request does not come back.
- `driverEarning` is what the driver keeps. `cashToCollect` is the cash he takes from the customer, `0.00` when the customer pays by wallet.
- The list is empty when the driver is offline or cannot work now (see `blockers` in `GET /driver/status`).
- `customerName` and the cargo `photos` come with the request (a photo link works for one hour). The phone comes after accepting, in the trip.
- `groupId` is null for a shipment. See below for a grouped order.

#### A grouped order in the list

A grouped order (one pickup, many drop-offs) comes as one request with `groupId` and `stops`:

```json
{
  "id": "52", "groupId": "4", "sentAt": "...", "expiresAt": "...", "secondsLeft": 24, "distanceToPickupM": 3120,
  "testMode": false,
  "customerName": "Mona Ali", "customerRating": { "average": 4.8, "count": 12 },
  "photos": [{ "id": "18", "url": "https://..." }],
  "shipmentId": null, "cargoCategoryId": null, "sizeOptionId": null, "cargoDescription": null,
  "itemCount": 3, "isFragile": false, "weightKg": 60, "helpersCount": 1,
  "pickup": { "address": "...", "lat": 30.0444, "lng": 31.2357, "notes": "Gate 2" },
  "dropoff": { "address": "...", "lat": 30.0131, "lng": 31.2089, "notes": null },
  "pickupType": "now", "pickupWindowStart": "...", "pickupWindowEnd": "...",
  "routeDistanceM": 21400, "routeDurationS": 3100,
  "paymentMethod": null, "farePaidBy": null,
  "fareAmount": "1285.06", "commissionAmount": "192.76", "driverEarning": "1092.30",
  "cashToCollect": "820.62", "cashAtPickup": "365.26", "stopsCount": 3,
  "stops": [
    { "order": 1, "shipmentId": "29", "cargoCategoryId": "1", "sizeOptionId": "4", "cargoDescription": "2 boxes",
      "itemCount": 1, "isFragile": false, "weightKg": 20,
      "dropoff": { "address": "...", "lat": 30.0131, "lng": 31.2089, "notes": null },
      "routeDistanceM": 5632, "routeDurationS": 811, "paymentMethod": "cash", "farePaidBy": "sender",
      "fareAmount": "365.26", "commissionAmount": "54.79", "driverEarning": "310.47", "cashToCollect": "365.26" }
  ]
}
```

- The money, the weight, the items and the distance on top are the totals of the drop-offs. `dropoff` on top is the first drop-off.
- `cashAtPickup` is the cash the driver takes at the pickup (drop-offs paid by the sender in cash). `cashToCollect` is all the cash of the order.
- The cargo, the payment and the money of each drop-off are in `stops`, in the order the customer chose. The driver can deliver in any order.
- The vehicle carries all the drop-offs together, so `weightKg` must fit it.

### POST /driver/offers/:id/accept

No body. Returns `201` with `{ "trip": { ... } }`, see Driver trips. For a grouped order the server makes one trip per drop-off, all for this driver, and returns the trip of the first drop-off.

Errors: `OFFER_EXPIRED` (the time is over), `OFFER_GONE` (another driver took it, or the customer cancelled), `SCHEDULE_CONFLICT` (the driver has another trip at that time), `NOT_ONLINE`, and the blockers of `POST /driver/online` like `POLICIES_NOT_ACCEPTED`

### POST /driver/offers/:id/decline

No body. Returns the offers that are left, `{ "offers": [ ... ] }`.

Errors: `OFFER_EXPIRED`, `OFFER_GONE`

## Driver trips

A trip is a shipment the driver accepted. A trip has everything a request has, plus:

```json
{
  "trip": {
    "id": "7", "status": "assigned",
    "customer": { "name": "Mariam Adel", "phone": "+201012345678" },
    "recipient": { "name": "Mona", "phone": "+201098765432" },
    "vehicleFit": null, "cashStatus": null, "deliveryCodeVerified": false, "deliveryCodeAttemptsLeft": 5,
    "plannedStartAt": "...", "plannedEndAt": "...", "startedAt": null, "loadedAt": null, "deliveredAt": null,
    "cancelledAt": null, "cancellationParty": null, "cancellationReason": null, "createdAt": "...",
    "photos": { "pickup": [ { "id": "3", "url": "https://...", "uploadedAt": "..." } ], "delivery": [] }
  }
}
```

- `status` is `assigned`, `heading_to_pickup`, `arrived_at_pickup`, `loaded`, `heading_to_dropoff`, `arrived_at_dropoff`, `delivered` or `cancelled`.
- The phones are there only while the trip is running. After `delivered` or `cancelled` they are null.
- `recipient` is null when the customer did not add one.
- `cashStatus` is null until the driver takes the cash, then `collected`, or `charged_to_sender` when the recipient refused to pay.
- `photos` comes with one trip (`GET /driver/trips/:id`, `current` and every step below), not in the list.
- `groupId` and `group` are null for a shipment. See "A grouped trip" below.

### GET /driver/trips/current

The trip the driver is working on now, or the next one he accepted. `{ "trip": null }` when there is none. Call it when the app opens.

In a grouped trip it is the drop-off the driver arrived at, or else the first drop-off not delivered yet.

### GET /driver/trips?status=active&page=1

`status` is `active` (default) or `finished`. 20 per page. Returns `trips`, `page` and `hasMore`.

### GET /driver/trips/:id

### The steps of a trip

```
assigned -> heading_to_pickup -> arrived_at_pickup -> loaded -> heading_to_dropoff -> arrived_at_dropoff -> delivered
```

Every step returns `{ "trip": { ... } }`. A step in the wrong order returns `409` with `WRONG_STEP` and the trip `status` now.

| Screen | Request | Body |
|---|---|---|
| Navigate to pickup | `POST /driver/trips/:id/start` | `{ "lat": 30.05, "lng": 31.33 }` (needed), `accuracyM` (optional) |
| I've arrived (pickup) | `POST /driver/trips/:id/arrive-pickup` | `{ "lat", "lng", "accuracyM" }` (optional) |
| Cargo photos | `PUT /driver/trips/:id/photos/pickup` | the photo itself |
| Cargo loaded | `POST /driver/trips/:id/loaded` | `{ "cashCollected": true }` when `cashToCollect` is taken at pickup |
| Start trip | `POST /driver/trips/:id/depart` | `{ "vehicleFit": "suitable" }` |
| I've arrived (drop-off) | `POST /driver/trips/:id/arrive-dropoff` | `{ "lat", "lng", "accuracyM" }` (optional) |
| Delivery code | `POST /driver/trips/:id/verify-code` | `{ "code": "4821" }` |
| Delivery photos | `PUT /driver/trips/:id/photos/delivery` | the photo itself |
| Complete delivery | `POST /driver/trips/:id/deliver` | `{ "payment": "collected" }` when the recipient pays |

#### POST /driver/trips/:id/start

The driver goes online with this location. The server checks the driver again, because a scheduled trip may be accepted days before.

Errors: `ANOTHER_TRIP_RUNNING` (with `tripId`), `VEHICLE_CHANGED`, the blockers of `POST /driver/online` like `LICENSE_EXPIRED` or `DEBT_OVER_LIMIT`, `INVALID_INPUT`

While a trip is running (`heading_to_pickup` to `arrived_at_dropoff`) the driver cannot go offline: `POST /driver/offline` returns `TRIP_RUNNING` with `tripId`.

#### PUT /driver/trips/:id/photos/pickup and /photos/delivery

Same as the other photos: the body is the photo (`image/jpeg`, `png` or `webp`, up to 5 MB). Pickup photos only at `arrived_at_pickup`, delivery photos only at `arrived_at_dropoff`. At most 6 of each. Returns `201`.

Errors: `WRONG_STEP`, `TOO_MANY_PHOTOS`, `UNSUPPORTED_IMAGE`, `INVALID_IMAGE`, `STORAGE_FAILED`

#### POST /driver/trips/:id/loaded

Needs at least one pickup photo. When the shipment is cash and `farePaidBy` is `sender`, the driver takes `cashToCollect` from the customer now and sends `"cashCollected": true`.

Errors: `PHOTO_REQUIRED`, `CASH_NOT_COLLECTED` (with `amount`), `WRONG_STEP`

After this the driver cannot cancel the trip, only support can.

#### POST /driver/trips/:id/depart

`vehicleFit` is how the vehicle fitted the cargo: `suitable`, `too_small` or `too_large`. Needed.

#### POST /driver/trips/:id/verify-code

The recipient tells the driver the 4 digit code (the customer has it in `GET /shipments/:id`).

Errors: `WRONG_CODE` (with `attemptsLeft`), `CODE_LOCKED` (5 wrong codes, with `ticketId`: a high priority support ticket is opened with the customer by itself, and support gives a new code), `INVALID_INPUT`

#### POST /driver/trips/:id/deliver

Needs the right code and at least one delivery photo. When the shipment is cash and `farePaidBy` is `recipient`, send `"payment": "collected"`, or `"payment": "refused"` when the recipient did not pay (the amount goes on the customer's wallet).

Errors: `CODE_NOT_VERIFIED`, `PHOTO_REQUIRED`, `CASH_NOT_COLLECTED` (with `amount`), `WRONG_STEP`

When the trip is delivered with cash, the platform commission is taken from the driver wallet (`balance` in `GET /driver/status`).

### A grouped trip

A grouped order has one trip per drop-off. Each trip has the usual fields of its drop-off, plus `groupId` and `group`:

```json
{
  "group": {
    "id": "4", "stopsCount": 3,
    "fareAmount": "1285.06", "commissionAmount": "192.76", "driverEarning": "1092.30",
    "cashToCollect": "820.62", "cashAtPickup": "365.26",
    "stops": [
      { "tripId": "8", "status": "heading_to_dropoff", "order": 1, "shipmentId": "29",
        "cargoDescription": "2 boxes", "itemCount": 1, "isFragile": false, "weightKg": 20,
        "dropoff": { "address": "...", "lat": 30.0131, "lng": 31.2089, "notes": null },
        "routeDistanceM": 5632, "routeDurationS": 811, "paymentMethod": "cash", "farePaidBy": "sender",
        "fareAmount": "365.26", "commissionAmount": "54.79", "driverEarning": "310.47", "cashToCollect": "365.26",
        "recipient": { "name": "Mona", "phone": "+201012345678" }, "deliveryCodeVerified": false }
    ]
  }
}
```

The steps use the same requests, with any `tripId` of the order:

- **Together, for the whole order:** `start`, `arrive-pickup`, the pickup photos (one photo goes on every trip), `loaded` and `depart`. All the trips move at once.
- **`loaded`:** when `group.cashAtPickup` is more than `0.00`, the driver takes that amount and sends `"cashCollected": true`. `CASH_NOT_COLLECTED` has the total in `amount`.
- **One drop-off at a time, in any order:** `arrive-dropoff`, `verify-code` (each drop-off has its own code), the delivery photos and `deliver`, with the `tripId` of that drop-off from `group.stops`.
- **Cancel:** before loading, cancelling any trip cancels all of them, and the order goes back to searching for another driver.
- Each drop-off is paid to the driver wallet on its own when it is delivered.

### POST /driver/trips/:id/cancel

```json
{ "reason": "Flat tyre" }
```

The driver can cancel until the cargo is loaded. The shipment goes back to searching for another driver, and the customer does not lose the request.

Errors: `CARGO_LOADED`, `TRIP_FINISHED`, `INVALID_INPUT`

## Driver wallet

Everything under `/driver/wallet` needs a driver account with a saved profile, otherwise `PROFILE_REQUIRED`.

A cash trip puts the platform commission on the driver as a debt (the balance goes down). A wallet trip adds the earning to the balance. When the debt passes the limit the driver cannot go online until he pays it by InstaPay to the company account (`companyInstapayHandle` in `GET /catalog`) and the admin confirms it.

### GET /driver/wallet

```json
{
  "wallet": {
    "balance": "-155.00", "debtLimit": "1000.00", "debtLimitOverride": null, "debtLeft": "845.00", "blocked": false,
    "pendingSettlements": { "count": 1, "amount": "100.00" },
    "pendingPayout": null,
    "today": { "net": "1200.00", "trips": 3 },
    "week": { "net": "5400.00", "trips": 14 }
  }
}
```

- `balance` below zero is what the driver owes. Above zero is what the platform owes him.
- `debtLeft` is how much more debt fits before the limit. `blocked` is true when the debt passed it (`debt_over_limit` in `GET /driver/status`).
- `today.net` is what the driver kept from the trips delivered today (cash or wallet, after the commission) plus late cancel fees he got. `trips` counts delivered trips only. It is not the wallet movement.
- `week` is the same from Saturday. Days are by Cairo time.
- `pendingPayout` is the amount of the weekly transfer that waits for the admin, or null. It stays in the balance until it is paid.

### GET /driver/wallet/transactions?page=1

20 per page, newest first. Returns `transactions`, `page` and `hasMore`.

```json
{ "id": "52", "type": "commission_charge", "amount": "-94.53", "balanceAfter": "-155.00", "tripId": "7", "shipmentId": "12", "settlementId": null, "payoutId": null, "note": null, "createdAt": "..." }
```

| `type` | Sign | When |
|---|---|---|
| `trip_earning` | + | a wallet trip was delivered |
| `commission_charge` | - | a cash trip was delivered |
| `cancellation_compensation` | + | the customer cancelled late |
| `coupon_compensation` | + | a cash trip with a coupon |
| `debt_settlement` | + | the admin confirmed a debt payment (`settlementId`) |
| `payout` | - | the weekly transfer to the driver (`payoutId`) |
| `refund_charge`, `collected_cash_charge` | - | a refund the driver has to cover |
| `manual_adjustment` | + or - | a correction by the admin, the reason is in `note` |

### POST /driver/wallet/settlements?amount=155&reference=123456789012

Pays the debt. The body is the receipt photo, like the other photos. `amount` is at most the debt that is not covered by waiting payments. `reference` is optional. Returns `201` with `{ "settlement": { ... } }`, the same shape as a top-up: `id`, `amount`, `status`, `reference`, `rejectionReason`, `proofUrl`, `createdAt`, `reviewedAt`.

Errors: `INVALID_INPUT` (for `amount` it has `max`), `NOTHING_TO_SETTLE` (no debt left to pay, has `balance`), `TOO_MANY_PENDING` (3 are waiting), `TRANSFER_USED`, `PROFILE_REQUIRED`, `UNSUPPORTED_IMAGE`, `INVALID_IMAGE`, `STORAGE_FAILED`

### GET /driver/wallet/settlements?page=1

The driver's debt payments, 20 per page, newest first. Returns `settlements`, `page` and `hasMore`.

### GET /driver/wallet/payouts?page=1

The weekly transfers to the driver, 20 per page, newest first. Returns `payouts`, `page` and `hasMore`. Each one has `id`, `amount`, `status` (`requested`, `paid`, `rejected`), `reference`, `rejectionReason`, `account` (method, holderName, bankName, accountLast4), `createdAt` and `processedAt`.

The driver does not ask for a payout. Every week on `driverPayoutWeekday` (0 is Sunday) the server makes one for the whole balance of each driver who has a positive balance and an approved payout account. The driver gets an email when it is paid or rejected.

## Payout account

For any logged in user. Drivers get their earnings here every week, customers use it to take money out of their wallet.

### GET /me/payout-account

Returns `{ "payoutAccount": { ... } }` or `{ "payoutAccount": null }`. Only the last 4 digits of the account are returned.

### PUT /me/payout-account

```json
{ "method": "bank_account", "holderName": "Ahmed Hassan", "bankName": "National Bank of Egypt", "accountNumber": "EG380019000500000000263180002" }
```

- `method` is `bank_account` or `wallet`. `bankName` is needed for a bank, and for a wallet it can be the provider (`Vodafone Cash`).
- A new account replaces the old one and waits for the admin again. Returns `201`.

## Shipments

Everything under `/shipments` needs a customer account. Others get `403` with `ROLE_REQUIRED`.

The steps: make the shipment, add photos of the cargo, ask for prices, accept one, then send the request. Until it is sent the shipment is a `draft` and can change.

Every request below returns `{ "shipment": { ... } }`:

```json
{
  "shipment": {
    "id": "12", "status": "draft",
    "cargoCategoryId": "1", "sizeOptionId": "3", "cargoDescription": "A sofa and 2 chairs", "itemCount": 3,
    "isFragile": false, "weightKg": 120, "helpersCount": 1, "requestedVehicleTypeId": null,
    "pickup": { "address": "...", "lat": 30.0444, "lng": 31.2357, "notes": "3rd floor", "zoneId": null },
    "dropoff": { "address": "...", "lat": 30.0131, "lng": 31.2089, "notes": null, "zoneId": null },
    "pickupType": "now", "pickupWindowStart": "...", "pickupWindowEnd": "...",
    "routeDistanceM": 12012, "routeDurationS": 1730,
    "paymentMethod": "cash", "farePaidBy": "sender", "recipient": { "name": "Mona", "phone": "+201012345678" },
    "deliveryCode": "4821",
    "createdAt": "...", "cancelledAt": null, "cancellationParty": null, "cancellationReason": null,
    "photos": [ { "id": "5", "url": "https://...", "uploadedAt": "..." } ],
    "quotes": [
      { "id": "30", "vehicleTypeId": "2", "status": "offered", "recommended": true,
        "transportAmount": "580.18", "helpersCount": 1, "helperFee": "50.00", "helpersAmount": "50.00",
        "returnDiscountAmount": "0.00", "groupDiscountAmount": "0.00", "couponCode": null, "couponDiscountAmount": "0.00",
        "amount": "630.18", "customerAmount": "630.18", "pricingSource": "rules", "pricingDetails": { },
        "expiresAt": "...", "acceptedAt": null }
    ],
    "acceptedQuote": null,
    "trip": null,
    "timeline": [ { "from": null, "to": "draft", "by": "customer", "reason": null, "at": "..." } ]
  }
}
```

- `routeDistanceM` and `routeDurationS` are worked out by the server from the two points. Do not send them.
- `deliveryCode` is shown to the customer only. The recipient tells it to the driver at the drop-off.
- `quotes` has only the prices that can still be accepted. `customerAmount` is what the customer pays.
- `groupId` is null, or the grouped order this shipment is a drop-off of. A drop-off can be read here (`GET /shipments/:id` and `/tracking`), but it changes only from its order: the other requests return `IN_GROUP` (with `groupId`).
- `url` opens the photo for 1 hour.
- `trip` is null until a driver accepts. After that:

```json
"trip": {
  "id": "7", "status": "assigned",
  "driver": { "id": "15", "name": "Ahmed Ali", "phone": "+201055512345" },
  "vehicle": { "vehicleTypeId": "2", "plateNumber": "ABC 123", "make": "Suzuki", "model": "Carry", "color": "White" },
  "plannedStartAt": "...", "startedAt": null, "loadedAt": null, "deliveredAt": null
}
```

- The driver's phone is null after the delivery. If the driver cancels, `trip` is null again and the shipment is back to `searching_driver`.
- A shipment that finds no driver in `driverSearchTimeoutMinutes` (30 minutes) is cancelled by the server, with `cancellationParty` `platform` and `cancellationReason` `no_driver_found`.
- A scheduled shipment is offered to drivers `scheduledSearchLeadMinutes` (60 minutes) before the pickup time, not before.

### GET /shipments?status=active&page=1

20 per page, newest first. `status` is `active` (searching, assigned or on the way), `draft`, `searching_driver`, `driver_assigned`, `in_progress`, `delivered` or `cancelled`. Returns `shipments` (short: id, status, addresses, `pickupWindowStart`, `vehicleTypeId` and `customerAmount` of the accepted price), `page` and `hasMore`.

The drop-offs of a grouped order are not in this list. They are in `GET /shipment-groups`.

### POST /shipments

```json
{
  "cargoCategoryId": "1", "sizeOptionId": "3", "cargoDescription": "A sofa and 2 chairs", "itemCount": 3,
  "isFragile": false, "weightKg": 120, "helpersCount": 1,
  "pickup": { "address": "...", "lat": 30.0444, "lng": 31.2357, "notes": "3rd floor" },
  "dropoff": { "address": "...", "lat": 30.0131, "lng": 31.2089 },
  "pickupType": "scheduled", "pickupAt": "2026-11-20T09:30:00+02:00",
  "paymentMethod": "cash", "farePaidBy": "recipient",
  "recipientName": "Mona", "recipientPhone": "+201012345678"
}
```

- Needed: `cargoCategoryId`, `cargoDescription`, `itemCount`, `pickup`, `dropoff`, `pickupType`, `paymentMethod`.
- `sizeOptionId` must be one of the sizes of the category (from `GET /catalog`). `weightKg` and the size are used to choose the vehicles that fit.
- `helpersCount` is 0 to 20. `requestedVehicleTypeId` is optional.
- `pickupType` is `now` or `scheduled`. A scheduled pickup needs `pickupAt`, at least `minScheduleLeadMinutes` from now and at most 30 days. The driver comes within 1 hour from that time.
- `paymentMethod` is `cash` or `wallet`. `farePaidBy` is `sender` (default) or `recipient`. The recipient can only pay cash, and then `recipientName` and `recipientPhone` are needed.
- Pickup and drop-off must be at least 200 m apart.

Returns `201`. Errors: `INVALID_INPUT`, `SAME_PLACE`

### GET /shipments/:id

### GET /shipments/:id/tracking

For the trip screen. Call it every 10 seconds after a driver accepts. It is small, so the app does not need to load the whole shipment each time.

```json
{
  "tracking": {
    "shipmentStatus": "in_progress", "tripId": "7", "tripStatus": "heading_to_dropoff",
    "signal": "live", "nextStop": "dropoff",
    "driverLocation": { "lat": 30.0213, "lng": 31.2219, "accuracyM": 12.5, "recordedAt": "..." },
    "distanceToNextStopM": 4120
  }
}
```

- `driverLocation`: for a pickup `now` it is there from accepting. For a `scheduled` pickup it is there from `start`, so the customer does not see the driver days before. It is null before that and after the delivery.
- `signal` is `live`, or `lost` when the last location is older than `locationStaleSeconds` (2 minutes). Show the last location with a "no signal" note. It is null when `driverLocation` is null.
- `nextStop` is `pickup` or `dropoff`, null when `driverLocation` is null. `distanceToNextStopM` is a straight line, not the road.
- `tripId` and `tripStatus` are null before a driver accepts.

Errors: `NOT_FOUND`

### POST /shipments/:id/share-link

A tracking link for the recipient, after a driver accepts. The customer sends it to the recipient (WhatsApp, SMS). For a grouped order, make one for each drop-off with its own id (a drop-off is a shipment).

```json
{ "shareLink": { "url": "https://.../t/Xy3...", "expiresAt": "..." } }
```

- The `url` is shown **only now**, the server keeps only a fingerprint of it. A new link stops the old one.
- It works for 7 days, until the customer stops it, and shows only the status after the delivery.
- `GET /shipments/:id` has `shareLink`: `{ "active": true, "expiresAt": "..." }` (not the url).

Errors: `NO_DRIVER_YET` (no driver yet, or the trip ended), `NOT_FOUND`

### DELETE /shipments/:id/share-link

Stops the link. Returns `{ "revoked": 1 }`.

### GET /track/:token (no login)

What the link shows. The page at `/t/:token` uses it.

```json
{
  "tracking": {
    "status": "on_the_way", "driver": { "firstName": "Ahmed" },
    "vehicle": { "typeAr": "ربع نقل", "typeEn": "Quarter truck", "color": "White" },
    "signal": "live", "location": { "lat": 30.03, "lng": 31.22, "recordedAt": "..." }, "distanceM": 4120,
    "atAnotherStop": false, "updatedAt": "..."
  }
}
```

- `status`: `waiting_driver`, `preparing` (the driver is going to the pickup or loading), `on_the_way`, `arrived`, `delivered`, `cancelled`.
- No phones and no addresses. The truck location is there only after loading (`on_the_way`, `arrived`), so the sender address does not show. `distanceM` is a straight line to the drop-off.
- In a grouped order, while the truck is stopped at another drop-off, `atAnotherStop` is `true` and `location` is `null`.
- A wrong, stopped or old link returns `404` `NOT_FOUND`.

### GET /t/:token (the page)

A small web page for the recipient, no app needed. It shows the status, the driver first name, the truck and a map (OpenStreetMap) when the truck location is there, and asks `GET /track/:token` again every 15 seconds. Arabic, or English when the phone is in English.

### PATCH /shipments/:id

Same fields, only what changes. Only a `draft`, and not after a price is accepted. A change makes the old prices useless, ask for new ones.

Errors: `INVALID_INPUT`, `WRONG_STATUS`, `PRICE_ACCEPTED` (withdraw the price first), `NOT_FOUND`

### PUT /shipments/:id/photos

The body is the photo itself, the same as the driver photos (`image/jpeg`, `image/png` or `image/webp`, at most 5 MB). At most 10 photos. Returns `201`.

`DELETE /shipments/:id/photos/:photoId` removes one.

Errors: `TOO_MANY_PHOTOS`, `INVALID_IMAGE`, `UNSUPPORTED_IMAGE`, `TOO_LARGE`, `STORAGE_FAILED`, `PRICE_ACCEPTED`, `WRONG_STATUS`

### POST /shipments/:id/quotes

```json
{ "couponCode": "WASLA50" }
```

The body is optional. Makes one price for every vehicle type that can carry the cargo. The smallest one has `recommended: true`. The transport price is `(baseFare + distanceKm x perKmRate) x (1 + 0.20 x load + 0.15 x traffic)`, where `load` is how full the vehicle is (0 to 1, from the weight or the size, the higher one). With no weight and no size it is 0.5. `pricingDetails` has `loadPct`, `loadAmount` and `loadKnown`. In a group order the load is the whole order. `traffic` is the extra trip time (0 on a clear road, 1 when the time doubles or more), read from TomTom for the pickup time. If it is not available the price is made without it: `trafficDelayPct` is null and `trafficAmount` is `0.00`. A price is valid for 15 minutes, and asking again replaces the old prices. Returns `201`.

For a `now` pickup the pickup time starts again from now.

With `couponCode` (small or capital letters), each price has `couponCode`, `couponDiscountAmount` and `customerAmount` (`amount` minus the discount, what the customer pays). A price below the coupon's minimum order gets no discount. To change or remove the coupon, ask for prices again. One coupon per shipment.

Errors: `PHOTO_REQUIRED` (add a photo first), `NO_VEHICLE_FITS`, `SCHEDULE_TOO_SOON` (the scheduled time is too close now, change `pickupAt`), `PRICE_ACCEPTED`, and for the coupon (all with `field: "couponCode"`): `COUPON_INVALID`, `COUPON_NOT_STARTED` (with `startsAt`), `COUPON_EXPIRED`, `COUPON_USED_UP`, `COUPON_ALREADY_USED`, `COUPON_MIN_ORDER` (with `minOrderAmount`, no price is high enough)

### POST /shipments/:id/quotes/:quoteId/accept

No body. The other prices become `rejected`, and the shipment cannot change until the price is withdrawn.

A coupon on the price is used here. It comes back if the price is withdrawn or the shipment is cancelled. The coupon is checked again, so the coupon errors above can come here too.

Errors: `QUOTE_EXPIRED`, `QUOTE_OUTDATED` (the shipment changed after this price), `QUOTE_NOT_AVAILABLE`, `PRICE_ACCEPTED`, `NOT_FOUND`, the coupon errors

### POST /shipments/:id/withdraw-price

No body. Cancels the accepted price, so the shipment can change again. Ask for new prices after that.

Errors: `PRICE_NOT_ACCEPTED`

### POST /shipments/:id/request

No body. Sends the shipment to the drivers, the status becomes `searching_driver`.

Errors: `PRICE_NOT_ACCEPTED`, `PRICE_TOO_OLD` (the pickup time passed, withdraw and ask again), `POLICIES_NOT_ACCEPTED`, `WALLET_NEGATIVE` (has `balance`), `WALLET_TOO_LOW` (has `available` and `needed`, top up or pay cash)

### POST /shipments/:id/cancel

```json
{ "reason": "Changed my mind" }
```

`reason` is optional.

- `draft` or `searching_driver`: cancelled for free.
- A driver accepted but did not start yet (`trip.status` is `assigned`): cancelled for free.
- The driver is on the way (`heading_to_pickup` or `arrived_at_pickup`): there is a fee (`cancellationFee` in settings, 50 EGP). The first call returns `CANCEL_FEE` with `fee`. Show it to the customer, and if they agree send again with `"acceptFee": true`. The fee is taken from the customer wallet and goes to the driver. A wallet below zero blocks new requests until it is paid.
- After loading the customer cannot cancel.

Errors: `CANCEL_FEE` (with `fee`), `CARGO_LOADED`, `WRONG_STATUS`

## AI cargo image analysis

### POST /ai/cargo/analyze (customer)

Send the photo itself as the body with `Content-Type: image/jpeg`, `image/png` or `image/webp` (5 MB at most). At most 10 photos a minute for each customer.

Returns the items the AI sees in the photo, one vehicle type and one cargo category (a `code` from `GET /catalog`, or null) for the whole shipment. Sizes are in cm and weights in kg. They are estimates to help the customer. The price uses only the weight and size saved in the shipment. `packed_space_m3` is for one item, multiply it by `quantity`.

```json
{
  "recommended_vehicle_type_code": "quarter_truck",
  "recommended_cargo_category_code": "furniture",
  "products": [
    {
      "item_name": "كنبة",
      "quantity": 1,
      "suitable_vehicle_type": "ربع نقل",
      "is_disassemblable": true,
      "dimensions_cm": { "length": 180, "width": 85, "height": 75 },
      "disassembled_dimensions_cm": { "length": 90, "width": 85, "height": 40 },
      "packed_dimensions_cm": { "length": 90, "width": 85, "height": 40 },
      "packed_space_m3": { "min": 0.28, "max": 0.36 },
      "dimension_source": "packaging_or_product_label",
      "visible_product_reference": "Model ABC; package dimensions 90 × 85 × 40 cm",
      "packing_note": "فك الأرجل ورصّ القطع المسطحة بجانب بعضها",
      "estimated_weight_kg": { "min": 35, "max": 55 },
      "material": "قماش وخشب",
      "confidence": 0.82
    }
  ]
}
```

Errors: `UNSUPPORTED_IMAGE` (415), `INVALID_IMAGE`, `NO_CARGO_DETECTED` (422), `TOO_MANY_REQUESTS`, `AI_NOT_CONFIGURED` (503, the server has no `GEMINI_API_KEY`), `AI_TIMEOUT` (504), `AI_PROVIDER_ERROR`, `AI_PROVIDER_UNAVAILABLE` and `AI_INVALID_RESPONSE` (502, try again)

## Grouped orders

One pickup, many drop-offs, one vehicle. For example a shop sends 3 orders to 3 customers from its warehouse. Everything under `/shipment-groups` needs a customer account.

The steps: make the order (the pickup and the helpers), add the drop-offs and their photos, ask for prices, accept one, then send the request. Each drop-off is a shipment with its own cargo, recipient, payment and delivery code.

Every request below returns `{ "group": { ... } }`:

```json
{
  "group": {
    "id": "4", "status": "draft",
    "pickup": { "address": "...", "lat": 30.0444, "lng": 31.2357, "notes": "Gate 2", "zoneId": null },
    "helpersCount": 1,
    "pickupType": "now", "pickupWindowStart": "...", "pickupWindowEnd": "...",
    "driver": null, "vehicle": null,
    "createdAt": "...", "cancelledAt": null, "cancellationParty": null, "cancellationReason": null,
    "stops": [
      { "id": "41", "order": 1, "status": "draft",
        "cargoCategoryId": "1", "sizeOptionId": "3", "cargoDescription": "2 boxes", "itemCount": 2, "isFragile": false,
        "weightKg": 50, "dropoff": { "address": "...", "lat": 30.0131, "lng": 31.2089, "notes": null, "zoneId": null },
        "routeDistanceM": 5200, "routeDurationS": 749, "paymentMethod": "cash", "farePaidBy": "recipient",
        "recipient": { "name": "Mona", "phone": "+201012345678" }, "deliveryCode": "4821",
        "photos": [ { "id": "9", "url": "https://...", "uploadedAt": "..." } ], "trip": null }
    ],
    "quotes": [
      { "vehicleTypeId": "2", "status": "offered", "recommended": true,
        "transportAmount": "800.00", "helpersAmount": "100.00", "groupDiscountAmount": "45.00",
        "couponCode": null, "couponDiscountAmount": "0.00", "amount": "855.00", "customerAmount": "855.00",
        "expiresAt": "...", "acceptedAt": null,
        "stops": [
          { "stopId": "41", "quoteId": "77", "transportAmount": "420.00", "helpersCount": 1, "helperFee": "50.00",
            "helpersAmount": "50.00", "groupDiscountAmount": "23.50", "couponDiscountAmount": "0.00",
            "amount": "446.50", "customerAmount": "446.50", "pricingDetails": { } }
        ] }
    ],
    "acceptedPrice": null
  }
}
```

- `status` is the status of the whole order: `draft`, `searching_driver`, `driver_assigned`, `in_progress`, `delivered` or `cancelled`. Each drop-off also has its own `status`.
- `stops` are in the delivery order. `order` is 1, 2, 3... The driver sees it as a suggestion and can deliver in another order.
- Every drop-off takes the pickup, the helpers and the pickup time of the order.
- `quotes` has one choice per vehicle type. The totals are for the whole order, and `stops` has the price of each drop-off. `customerAmount` of a drop-off is what its payer pays.
- `acceptedPrice` is the accepted choice, in the same shape, or null.
- `driver` and `vehicle` are the same as in the `trip` of each drop-off (one driver for the whole order), or null.
- `deliveryCode` is per drop-off. Share each one with its recipient only.
- A cancelled order shows the drop-offs that were cancelled with it.

### GET /shipment-groups?status=active&page=1

20 per page, newest first. `status` is the same as `GET /shipments`. Returns `groups` (short: `id`, `status`, `pickupAddress`, `stopsCount`, `pickupWindowStart`, `vehicleTypeId` and `customerAmount` of the accepted price), `page` and `hasMore`.

### POST /shipment-groups

```json
{ "pickup": { "address": "...", "lat": 30.0444, "lng": 31.2357, "notes": "Gate 2" }, "helpersCount": 1 }
```

`pickup` is needed. `helpersCount` is 0 to 20 (default 0). The same helpers load and unload at every drop-off, and each drop-off pays for them. Returns `201` with no drop-offs yet.

### GET /shipment-groups/:id

### PATCH /shipment-groups/:id

`pickup` and/or `helpersCount`. Only a `draft`, and not after a price is accepted. The drop-offs follow.

Errors: `INVALID_INPUT`, `SAME_PLACE` (with `stopId`, the pickup is too close to that drop-off), `WRONG_STATUS`, `PRICE_ACCEPTED`

### POST /shipment-groups/:id/stops

```json
{
  "cargoCategoryId": "1", "sizeOptionId": "3", "cargoDescription": "2 boxes", "itemCount": 2, "isFragile": false,
  "weightKg": 50, "dropoff": { "address": "...", "lat": 30.0131, "lng": 31.2089 },
  "paymentMethod": "cash", "farePaidBy": "recipient", "recipientName": "Mona", "recipientPhone": "+201012345678"
}
```

Adds a drop-off at the end. The same fields as `POST /shipments` without `pickup`, `helpersCount`, `pickupType`, `pickupAt` and `requestedVehicleTypeId` (they come from the order). `recipientName` and `recipientPhone` are needed here. At most `maxGroupStops` (5) drop-offs. Adding one removes the prices, ask again. Returns `201`.

Errors: `INVALID_INPUT`, `SAME_PLACE`, `TOO_MANY_STOPS` (with `max`), `WRONG_STATUS`, `PRICE_ACCEPTED`

### PATCH /shipment-groups/:id/stops/:stopId

The same fields, only what changes.

### DELETE /shipment-groups/:id/stops/:stopId

Removes a drop-off. The last one cannot be removed, cancel the order instead.

Errors: `LAST_STOP`, `WRONG_STATUS`, `PRICE_ACCEPTED`, `NOT_FOUND`

### PUT /shipment-groups/:id/order

```json
{ "stopIds": ["43", "41", "42"] }
```

The new delivery order, with every drop-off once. Works while the order is a `draft`, even after a price is accepted (the price does not change).

Errors: `INVALID_INPUT`, `WRONG_STATUS`

### PUT /shipment-groups/:id/stops/:stopId/photos

The same as `PUT /shipments/:id/photos`, for one drop-off. `DELETE /shipment-groups/:id/stops/:stopId/photos/:photoId` removes one.

### POST /shipment-groups/:id/quotes

```json
{ "pickupType": "scheduled", "pickupAt": "2026-11-22T09:30:00+02:00", "couponCode": "WASLA50" }
```

`pickupType` is needed (`now` or `scheduled`, the same rules as a shipment), and it is set on every drop-off. `couponCode` is optional. Returns `201`.

- The order needs at least 2 drop-offs, each with a photo.
- Each drop-off is priced alone, from the pickup to its drop-off, like a shipment. Then the group discount (`groupDiscountPct` in settings, 5%) comes off each one.
- Only vehicles that can carry all the drop-offs together are offered (their weights and sizes are added up).
- One coupon per order: it goes on one drop-off, the most expensive one that reaches the coupon's minimum order.
- A price is valid for 15 minutes. Asking again replaces the old prices.

Errors: `INVALID_INPUT`, `GROUP_TOO_SMALL` (with `min`), `PHOTO_REQUIRED` (with `stopId`), `NO_VEHICLE_FITS`, `WRONG_STATUS`, `PRICE_ACCEPTED`, the coupon errors of `POST /shipments/:id/quotes`

### POST /shipment-groups/:id/quotes/accept

```json
{ "vehicleTypeId": "2" }
```

Accepts that choice for every drop-off at once. After that the order and its drop-offs cannot change until the price is withdrawn.

Errors: `QUOTE_EXPIRED`, `QUOTE_OUTDATED` (the order changed after the price), `PRICE_ACCEPTED`, `NOT_FOUND`, the coupon errors

### POST /shipment-groups/:id/withdraw-price

No body. Errors: `PRICE_NOT_ACCEPTED`, `WRONG_STATUS`

### POST /shipment-groups/:id/request

No body. Sends the whole order to the drivers, every drop-off becomes `searching_driver`. The drop-offs paid by `wallet` are paid together here.

Errors: `PRICE_NOT_ACCEPTED`, `GROUP_TOO_SMALL`, `PRICE_TOO_OLD`, `POLICIES_NOT_ACCEPTED`, `WALLET_NEGATIVE`, `WALLET_TOO_LOW` (`needed` is the total of the wallet drop-offs), `WRONG_STATUS`

### GET /shipment-groups/:id/tracking

Where the driver is, for the whole order. Call it every 10 to 15 seconds while the order is on the way.

```json
{
  "tracking": {
    "status": "in_progress", "signal": "live",
    "driverLocation": { "lat": 30.0464, "lng": 31.2377, "accuracyM": 12, "recordedAt": "..." },
    "stops": [
      { "stopId": "41", "order": 1, "status": "in_progress", "tripId": "8", "tripStatus": "heading_to_dropoff",
        "nextStop": "dropoff", "distanceToNextStopM": 2380 }
    ]
  }
}
```

- `signal` and `driverLocation` follow the same rule as `GET /shipments/:id/tracking` (from accepting for `now`, from `start` for `scheduled`).
- For each drop-off: `nextStop` is `pickup` (the driver is going to the pickup) or `dropoff` (going to this drop-off), and `distanceToNextStopM` is the straight distance to it. Both are null when there is no driver location and after delivery.

### POST /shipment-groups/:id/cancel

```json
{ "reason": "Changed my mind", "acceptFee": true }
```

Cancels every drop-off at once. A single drop-off cannot be cancelled after the request.

- `draft` or `searching_driver`: free.
- A driver accepted but did not start: free.
- The driver started (on the way, or at the pickup): there is a fee for **every** drop-off (`cancellationFee` in settings, 50 each). Without `"acceptFee": true` it returns `CANCEL_FEE` with `fee` (the total), `feePerStop` and `stops`, and nothing is cancelled. Show it and ask the customer.
- After loading: `CARGO_LOADED`, the customer has to contact support.
- The wallet money and the coupon come back. The fee comes out of the customer wallet (even below zero) and goes to the driver.

Errors: `CANCEL_FEE`, `CARGO_LOADED`, `WRONG_STATUS`

## Wallet

Everything under `/me/wallet` needs a customer account. The customer sends money to the company account by InstaPay (`companyInstapayHandle` in `GET /catalog`), uploads the receipt, and the admin confirms it. Then the money is in the wallet and a shipment with `paymentMethod` `wallet` can be requested.

### GET /me/wallet

```json
{
  "wallet": {
    "balance": "370.00", "available": "370.00",
    "pendingTopups": { "count": 1, "amount": "500.00" },
    "pendingWithdrawal": null,
    "defaultPaymentMethod": "wallet"
  }
}
```

- `balance` can be below zero (a late cancel fee, or a recipient who did not pay). Then new requests are blocked until it is topped up.
- `available` is what can be spent now: the balance without `pendingWithdrawal`, the amount of a withdrawal that waits for the admin (or null).
- `pendingTopups` are the requests the admin did not check yet. They are not in the balance.

### PUT /me/wallet/payment-method

```json
{ "method": "wallet" }
```

The method the app selects first in a new shipment: `cash`, `wallet` or `null`. Returns the wallet.

### GET /me/wallet/transactions?page=1

20 per page, newest first. Returns `transactions`, `page` and `hasMore`.

```json
{ "id": "31", "type": "trip_payment", "amount": "-630.18", "balanceAfter": "369.82", "shipmentId": "12", "topupId": null, "withdrawalId": null, "note": null, "createdAt": "..." }
```

| `type` | Sign | When |
|---|---|---|
| `top_up` | + | the admin confirmed a top-up (`topupId`) |
| `trip_payment` | - | a wallet shipment was requested (`shipmentId`) |
| `refund` | + | a paid shipment was cancelled (`shipmentId`) |
| `cancellation_fee` | - | a late cancel (`shipmentId`) |
| `recipient_refused_charge` | - | the recipient did not pay the driver (`shipmentId`) |
| `withdrawal` | - | money sent back to the customer (`withdrawalId`) |
| `manual_adjustment` | + or - | a correction by the admin, the reason is in `note` |

### POST /me/wallet/topups?amount=500&reference=123456789012

The body is the receipt photo (`image/jpeg`, `png` or `webp`, up to 5 MB), like the other photos. `amount` is from `minTopupAmount` to `maxTopupAmount` (in `GET /catalog`). `reference` is the transfer number on the receipt, optional. Returns `201`:

```json
{
  "topup": {
    "id": "8", "amount": "500.00", "status": "awaiting_verification", "reference": "123456789012",
    "rejectionReason": null, "proofUrl": "https://...", "createdAt": "...", "reviewedAt": null
  }
}
```

- `status` is `awaiting_verification`, `verified` or `rejected` (with `rejectionReason`, and the customer gets an email).
- At most 3 requests can wait at the same time.

Errors: `INVALID_INPUT` (for `amount` it has `min` and `max`), `TOO_MANY_PENDING`, `TRANSFER_USED` (this transfer number was already confirmed), `UNSUPPORTED_IMAGE`, `INVALID_IMAGE`, `STORAGE_FAILED`

### GET /me/wallet/topups?page=1

The customer's top-ups, 20 per page, newest first. Returns `topups`, `page` and `hasMore`.

### POST /me/wallet/withdrawals

```json
{ "amount": "200.00" }
```

Asks to get money back from the wallet. It is sent by the admin to the customer's payout account (`PUT /me/payout-account`), which must be approved first. The amount is held until the admin pays or rejects, and one request can wait at a time. Returns `201`:

```json
{
  "withdrawal": {
    "id": "3", "amount": "200.00", "status": "requested", "reference": null, "rejectionReason": null,
    "account": { "method": "wallet", "holderName": "Mona Ali", "bankName": "Vodafone Cash", "accountLast4": "4567" },
    "createdAt": "...", "processedAt": null
  }
}
```

- `status` is `requested`, `paid` (with `reference`, the transfer number) or `rejected` (with `rejectionReason`). The customer gets an email for both.

Errors: `PAYOUT_ACCOUNT_REQUIRED` (with `accountStatus`: null, `pending` or `rejected`), `WITHDRAWAL_PENDING`, `INVALID_INPUT` (for `amount` it has `max`)

### POST /me/wallet/withdrawals/:id/cancel

No body. The customer takes back a request that still waits. It becomes `rejected` with `rejectionReason` `cancelled_by_customer`.

Errors: `ALREADY_REVIEWED` (with `status`), `NOT_FOUND`

### GET /me/wallet/withdrawals?page=1

20 per page, newest first. Returns `withdrawals`, `page` and `hasMore`.

## Notifications

Every logged in user has a list of notifications (a driver accepted, the shipment was delivered, a top-up was confirmed...). Each one is saved in the user's language (`language` in `GET /me`).

```json
{ "id": "51", "type": "driver_assigned", "title": "...", "body": "...",
  "data": { "shipmentId": "12", "groupId": null, "tripId": "7" }, "readAt": null, "createdAt": "..." }
```

`data` has the ids to open the right screen when the user taps it.

| `type` | Who gets it | When |
|---|---|---|
| `driver_assigned` | customer | a driver accepted |
| `driver_on_the_way` | customer | the driver started |
| `driver_at_pickup` | customer | the driver arrived at the pickup |
| `cargo_on_the_way` | customer | the cargo left the pickup |
| `driver_at_dropoff` | customer | the driver arrived at a drop-off |
| `delivered` | customer | a drop-off was delivered |
| `searching_again` | customer | the driver (or the admin) cancelled before loading, a new driver is being found |
| `no_driver_found` | customer | nobody accepted in time and the request was cancelled |
| `trip_cancelled_by_customer` | driver | the customer cancelled |
| `trip_cancelled_by_admin` | driver | the admin cancelled the trip |
| `topup_verified` / `topup_rejected` | customer | the admin checked a wallet top-up (`data.topupId`) |
| `withdrawal_paid` / `withdrawal_rejected` | customer | the admin handled a withdrawal (`data.withdrawalId`) |
| `settlement_verified` / `settlement_rejected` | driver | the admin checked a debt payment (`data.settlementId`) |
| `payout_paid` / `payout_rejected` | driver | the admin handled an earnings transfer (`data.payoutId`) |
| `driver_approved` / `driver_rejected` | driver | the admin reviewed the application |
| `document_rejected` | driver | the admin rejected a photo (`data.documentType`) |
| `payout_account_rejected` | customer or driver | the admin rejected the payout account (`data.payoutAccountId`) |
| `shipment_cancelled_by_admin` | customer | the admin cancelled the shipment (on the customer, or after loading) |
| `dispute_opened` | customer or driver | the other side opened a dispute on their trip (`data.disputeId`) |
| `dispute_response` | customer or driver | the other side answered their dispute (`data.disputeId`) |
| `dispute_reminder` | customer or driver | 6 hours left to answer a dispute (`data.disputeId`) |
| `dispute_update` | customer and driver | Wasla asked for photos or wrote to both sides (`data.disputeId`, the note is in the body) |
| `dispute_resolved` | customer and driver | Wasla decided the dispute (`data.disputeId`) |
| `delivery_code_locked` | customer | the driver entered a wrong code too many times, support will send a new code (`data.ticketId`) |
| `ticket_opened` | customer or driver | support opened a ticket with them (`data.ticketId`) |
| `ticket_reply` | customer or driver | support answered a ticket (`data.ticketId`) |
| `ticket_resolved` | customer or driver | support resolved a ticket (`data.ticketId`) |

In a grouped order the steps before the drop-offs come once for the whole order (`data.shipmentId` is `null`), and `driver_at_dropoff` and `delivered` come for each drop-off.

The wallet and account ones are also sent by email.

### GET /me/notifications?page=1

Newest first, 20 per page. Returns `notifications`, `page`, `hasMore` and `unreadCount`.

### GET /me/notifications/unread-count

Returns `{ "unreadCount": 3 }`. Small, for the badge on the bell. Call it every 30 seconds or when the app opens.

### POST /me/notifications/:id/read

No body. Returns `notification` and `unreadCount`.

### POST /me/notifications/read-all

No body. Returns `{ "unreadCount": 0 }`.

### PUT /me/devices

```json
{ "fcmToken": "...", "platform": "android", "app": "customer" }
```

Saves the Firebase token of this phone, for push notifications later. `platform` is `android`, `ios` or `web`, and `app` is `customer`, `driver` or `admin` (the account needs that role). Send it after every login. A token used by another account moves to this one.

### DELETE /me/devices

```json
{ "fcmToken": "..." }
```

Returns `{ "removed": true }`.

## Ratings

After the delivery the customer rates the driver, and the driver rates the customer. One rating from each side for each shipment. A grouped order is rated once, as one job.

The tags come from `reviewTags` in `GET /catalog`: `customer_to_driver` tags for the customer, `driver_to_customer` tags for the driver.

Each side sees the other's rating as `{ "average": 4.67, "count": 3 }` (`average` is `null` before the first rating):

- The customer: `trip.driver.rating` in `GET /shipments/:id`, and `driver.rating` in `GET /shipment-groups/:id`.
- The driver: `customerRating` in each request of `GET /driver/offers`, and `customer.rating` in the trip.
- Everyone: their own `rating` in `GET /me`.

`GET /shipments/:id`, `GET /shipment-groups/:id` and `GET /driver/trips/:id` have:

- `canReview`: `true` when it is delivered and not rated yet. Show the rating screen.
- `myReview`: the rating already sent, or `null`.

```json
{ "id": "31", "rating": 5, "vehicleRating": 4, "serviceRating": 5, "comment": "Very careful",
  "tagIds": ["1", "2"], "createdAt": "..." }
```

### POST /shipments/:id/review (customer)

```json
{ "rating": 5, "vehicleRating": 4, "serviceRating": 5, "comment": "Very careful", "tagIds": ["1", "2"] }
```

`rating` (the driver, 1 to 5) is needed. `vehicleRating`, `serviceRating` (1 to 5), `comment` (500 letters) and `tagIds` (10 at most) are optional. Returns `201` with the shipment.

### POST /shipment-groups/:id/review (customer)

The same body, for the whole grouped order, after every drop-off is delivered. Returns `201` with the order. A drop-off alone returns `IN_GROUP`.

### POST /driver/trips/:id/review

```json
{ "rating": 4, "comment": "Cargo was ready", "tagIds": ["5"] }
```

`rating` (the customer) is needed. No vehicle or service rating. For a grouped trip any `tripId` of the order works, and it rates the order once. Returns `201` with the trip.

Errors: `NOT_DELIVERED`, `ALREADY_REVIEWED`, `INVALID_TAG` (a tag for the other side, or turned off, with `field: "tagIds"`), `INVALID_INPUT`, `NOT_FOUND`

## Chat

The customer and the driver chat from the moment the driver accepts until the trip is delivered or cancelled. Then the chat closes and stays readable. A grouped order has one chat for the whole order.

| Who | Path |
|---|---|
| Customer, one shipment | `/shipments/:id/chat` |
| Customer, grouped order | `/shipment-groups/:id/chat` |
| Driver | `/driver/trips/:id/chat` (in a grouped order any `tripId` of the order gives the same chat) |

`GET /shipments/:id`, `GET /shipment-groups/:id` and `GET /driver/trips/:id` have `chat`, or `null` before a driver accepts:

```json
{ "id": "12", "open": true, "closedAt": null, "unreadMessages": 2 }
```

Show `unreadMessages` on the chat button. If the driver cancels and another driver accepts, the chat is with the new driver.

### GET .../chat

```json
{
  "chat": { "id": "12", "open": true, "closedAt": null },
  "messages": [
    { "id": "40", "type": "text", "text": "The gate is on the left", "photoUrl": null, "location": null,
      "from": "customer", "mine": true, "createdAt": "...", "readAt": "..." },
    { "id": "41", "type": "location", "text": null, "photoUrl": null, "location": { "lat": 30.04, "lng": 31.23 },
      "from": "driver", "mine": false, "createdAt": "...", "readAt": null }
  ],
  "hasMore": false
}
```

- No query: the last 50 messages, oldest first. `hasMore` means there are older ones.
- `?before=<messageId>`: 50 messages before that one (scrolling up).
- `?after=<messageId>`: the messages after that one. Ask every 5 seconds while the chat is open on the screen, with the id of the last message you have.
- `type` is `text`, `image` or `location`. `photoUrl` works for one hour, load the chat again for a new link.
- Opening the chat marks the other side's messages as read. `readAt` on your own message means the other side saw it.

### POST .../chat

```json
{ "text": "I am at the gate" }
```

or

```json
{ "location": { "lat": 30.0444, "lng": 31.2357 } }
```

`text` is 1000 letters at most. Returns `201` with `{ "message": { ... } }`.

### PUT .../chat/photo

The photo itself as the body (`image/jpeg`, `image/png` or `image/webp`, 5 MB at most), like the shipment photos. Returns `201` with `{ "message": { ... } }`.

Errors: `NO_DRIVER_YET`, `CHAT_CLOSED`, `IN_GROUP` (a drop-off of a grouped order, use the order chat), `INVALID_INPUT`, `INVALID_IMAGE`, `NOT_FOUND`

## Support

The customer or the driver writes to Wasla support. Each problem is a ticket with messages.

```json
{ "id": "9", "category": "payment", "priority": "normal", "status": "open", "subject": "I was charged twice",
  "role": "customer", "tripId": null, "shipmentId": "52", "openedBy": "user", "resolutionNote": null,
  "createdAt": "...", "resolvedAt": null, "lastMessageAt": "..." }
```

- `category`: `account`, `trip`, `payment`, `safety` or `other`. A `safety` ticket is always `high` priority.
- `status`: `open` (waiting for support), `waiting_user` (support answered, waiting for you), `resolved`, `closed` (no more messages).
- `openedBy`: `user`, `admin` (support opened it with you) or `system` (opened by itself, like a locked delivery code).

A message: `{ "id": "20", "text": "...", "photoUrl": null, "from": "user", "createdAt": "...", "readAt": null }`. `from` is `user` or `support`.

### POST /me/tickets

```json
{ "category": "payment", "subject": "I was charged twice", "text": "Shipment 52 took 300 twice from my wallet",
  "shipmentId": "52" }
```

`subject` (150 letters) and `text` (2000 letters) are needed. `tripId` or `shipmentId` are optional and must be yours. A user with both accounts sends `role` (`customer` or `driver`). At most 5 open tickets at a time. Returns `201` with `{ ticket, messages }`.

### GET /me/tickets

Newest activity first, 20 per page (`?page=2`). `?status=active` (open or waiting) or `?status=done`. Each ticket has `unreadMessages` from support.

### GET /me/tickets/:id

`{ ticket, messages }`, oldest message first. Opening it marks the support messages as read.

### POST /me/tickets/:id/messages

`{ "text": "..." }`. A `waiting_user` ticket goes back to `open`. Returns `201` with `{ ticket, messages }`.

### PUT /me/tickets/:id/photo

The photo itself as the body, like the shipment photos. `?text=` adds words with it. Returns `201` with `{ ticket, messages }`.

Errors: `TICKET_CLOSED`, `TOO_MANY_TICKETS`, `ROLE_REQUIRED`, `INVALID_INPUT`, `INVALID_IMAGE`, `NOT_FOUND`

## Disputes

A dispute is a complaint about a trip that needs a decision, maybe with money back. The customer or the driver opens it after the trip ends (delivered or cancelled), within `disputeWindowDays` days (3, in `GET /catalog` settings). The other side answers once. Then Wasla decides. Both sides see everything in the dispute.

`GET /shipments/:id` and `GET /driver/trips/:id` have `dispute`:

```json
{ "tripId": "7", "canOpen": true, "openUntil": "...", "current": { "id": "4", "status": "awaiting_response" } }
```

`current` is the last dispute of the trip, or `null`. `dispute` is `null` before a driver accepts.

```json
{
  "id": "4", "tripId": "7", "shipmentId": "12", "groupId": null, "openedBy": "customer", "mine": true,
  "reason": "damaged_items", "description": "The table leg is broken",
  "requestedResolution": "partial_refund", "requestedAmount": "50.00",
  "status": "awaiting_response", "responseDueAt": "...", "response": null, "canRespond": false,
  "resolution": null, "customerAmount": null, "driverAmount": null, "refundBorneBy": null,
  "resolvedAt": null, "createdAt": "..."
}
```

- `status`: `awaiting_response` (the other side has until `responseDueAt` to answer, `disputeResponseHours` after opening, and gets a reminder 6 hours before), `under_review` (Wasla is deciding), `resolved` or `rejected`. After `responseDueAt` Wasla can decide without the answer.
- `response`: `{ "statement": "...", "at": "..." }` once the other side answers.
- `resolution`: `release_to_driver` (no refund), `refund_customer` (full refund), `split` (part refund), `no_financial_action` or `rejected`. `customerAmount` goes back to the customer wallet.

### POST /me/disputes

```json
{ "shipmentId": "12", "reason": "damaged_items", "description": "The table leg is broken",
  "requestedResolution": "partial_refund", "requestedAmount": "50.00" }
```

- The customer sends `shipmentId` (or `tripId`), the driver sends `tripId`. In a grouped order it is one drop-off.
- `reason` for the customer: `damaged_items`, `missing_items`, `late_delivery`, `driver_behavior`, `payment_issue`, `other`. For the driver: `customer_behavior`, `payment_issue`, `other`.
- `requestedResolution` (customer only): `review` (default), `full_refund` or `partial_refund` with `requestedAmount`. The most is what was paid for the trip and not given back, plus a late cancellation fee.
- The other side gets a notification. Returns `201` with `{ dispute, evidence, timeline }`.

### GET /me/disputes

Disputes on my trips, opened by me or by the other side. Newest first, 20 per page. `?status=active` or `?status=done`.

### GET /me/disputes/:id

```json
{
  "dispute": { ... },
  "evidence": [ { "id": "3", "url": "...", "from": "customer", "mine": true, "uploadedAt": "..." } ],
  "timeline": [ { "type": "opened", "from": null, "to": "open", "note": null, "by": "customer", "at": "..." } ]
}
```

`timeline` `type`: `opened`, `status_changed`, `evidence_added`, `response_added`, `evidence_requested` and `note_to_parties` (Wasla asks or tells both sides something, the text is in `note`), `resolved`. `by` is `customer`, `driver`, `support` or `system`.

### POST /me/disputes/:id/response

`{ "statement": "It was wrapped well at pickup" }`. Only the other side, once. The dispute goes to `under_review`. Returns `201`.

### PUT /me/disputes/:id/evidence

A photo as the body, like the shipment photos. 10 photos each at most. Returns `201`.

Errors: `TRIP_NOT_ENDED`, `DISPUTE_WINDOW_PASSED` (with `openUntil`), `DISPUTE_OPEN` (with `disputeId`), `DISPUTE_CLOSED`, `NOT_RESPONDENT`, `ALREADY_RESPONDED`, `TOO_MANY_PHOTOS`, `INVALID_INPUT`, `INVALID_IMAGE`, `NOT_FOUND`

## Admin

Everything under `/admin` needs an admin account. Others get `403` with `ROLE_REQUIRED`.

Nothing in the catalog can be deleted, because old shipments and trips point to it. Hide it instead with `"isActive": false`. Hidden items disappear from `GET /catalog` but stay in the admin lists.

Every change can have an optional `reason`, saved in the admin log with who made the change:

```json
{ "nameEn": "Furniture", "reason": "fix the spelling" }
```

`PATCH` requests only need the fields that change. `code` (and a few others, see below) cannot be changed after the item is created.

Errors for all admin requests: `INVALID_INPUT` (with `field`), `NOTHING_TO_UPDATE`, `NOT_FOUND`, `ALREADY_EXISTS` (with `field`, for example the same `code` twice)

### GET /admin/catalog

Same as `GET /catalog` but with hidden items too, all the settings, and the zone boundaries.

### Cargo categories and sizes

- `POST /admin/cargo-categories`: `code`, `nameAr`, `nameEn`, optional `sortOrder` (0 to 1000) and `isActive`
- `PATCH /admin/cargo-categories/:id`
- `POST /admin/cargo-categories/:id/sizes`: `code`, `nameAr`, `nameEn`, optional `approxVolumeM3`, `sortOrder`, `isActive`
- `PATCH /admin/cargo-sizes/:id`

`code` is 2 to 40 small English letters, numbers or `_`, for example `office_furniture`.

### Vehicle types

- `POST /admin/vehicle-types`: `code`, `nameAr`, `nameEn`, `maxPayloadKg`, `cargoVolumeM3`, `bedLengthM`, `bedWidthM`, `bedHeightM`, `baseFare`, `perKmRate`, optional `helperFee`, `suitableForAr`, `suitableForEn`, `minLicenseCategory`, `isActive`
- `PATCH /admin/vehicle-types/:id`

`minLicenseCategory` is `private`, `professional_3`, `professional_2` or `professional_1`. Prices can be numbers or text, with at most 2 decimals.

### Cities and zones

- `POST /admin/cities`: `code`, `nameAr`, `nameEn`, optional `isActive`
- `PATCH /admin/cities/:id`
- `GET /admin/zones` and `GET /admin/zones/:id`
- `POST /admin/zones`: `cityId`, `code`, `nameAr`, `nameEn`, `boundary`, optional `isActive`
- `PATCH /admin/zones/:id` (`cityId` and `code` cannot change)

`boundary` is a GeoJSON Polygon. Each point is `[longitude, latitude]` (longitude first), and the last point is the same as the first:

```json
{
  "type": "Polygon",
  "coordinates": [[[31.30, 30.03], [31.38, 30.03], [31.38, 30.09], [31.30, 30.09], [31.30, 30.03]]]
}
```

Map libraries give this format directly. Lines that cross each other are refused.

### Review tags

- `POST /admin/review-tags`: `code`, `nameAr`, `nameEn`, `sentiment`, `direction`, optional `isActive`
- `PATCH /admin/review-tags/:id` (`sentiment` and `direction` cannot change)

### Settings

- `GET /admin/settings`
- `PATCH /admin/settings`: any of the settings

`disputeWindowDays` (1 to 90) is how many days after a trip ends (delivered or cancelled) a dispute can be opened.

`dispatchRadiusM` is the farthest a request can reach. The search starts at 5 km and grows up to it (see `GET /driver/offers`).

```json
{
  "commissionRate": 0.15, "defaultDebtLimit": "1000.00", "driverOfferTimeoutSeconds": 30, "dispatchRadiusM": 10000,
  "cancellationFee": "50.00", "groupDiscountPct": 0.05, "maxGroupStops": 5, "minScheduleLeadMinutes": 30,
  "driverSearchTimeoutMinutes": 30, "scheduledSearchLeadMinutes": 60, "companyInstapayHandle": "wasla@instapay",
  "companyBankName": null, "companyBankAccount": null, "minTopupAmount": "50.00", "maxTopupAmount": "10000.00",
  "minDriverAge": 21, "driverPayoutWeekday": 0, "maxDeliveryCodeAttempts": 5, "locationStaleSeconds": 120,
  "autoOfflineAfterSeconds": 900, "maxDynamicMultiplier": 1.25, "backhaulDiscountAmount": "120.00",
  "backhaulMinDiscountPct": 0.1, "aiLowConfidenceThreshold": 0.6, "disputeResponseHours": 24, "disputeWindowDays": 3,
  "updatedBy": "1", "updatedAt": "..."
}
```

Rates are from 0 to 1 (`0.15` is 15%). `minTopupAmount` cannot be more than `maxTopupAmount`, and `autoOfflineAfterSeconds` must be more than `locationStaleSeconds`.

### Driver applications

- `GET /admin/drivers?status=pending&search=ahmed&page=1`: 20 per page, oldest first. `status` is `draft`, `pending`, `needs_fix` (pending with a rejected photo), `approved` or `rejected`. `search` looks in the name, email and phone. Returns `drivers` (each with `needsFix` and `pendingDocuments`), `page`, `pageSize` and `total`.
- `GET /admin/drivers/:id`: returns `driver` (name, email, phone, language, accountStatus, `rating`, and `lastReviews`: the last 10 ratings from customers, each with `customer` and `tags`) and `application`, the same as the driver sees plus `reviewedBy` on each photo, the full `payoutAccount.accountNumber`, the vehicle `cargoLengthM`, `cargoWidthM`, `cargoHeightM`, and `approvalMissing` (what stops the approval).

Every request below returns the same `{ driver, application }`.

### Reviewing a photo

- `POST /admin/driver-documents/:id/review`
- `POST /admin/vehicle-documents/:id/review`

```json
{ "decision": "approve", "expiresOn": "2030-06-30" }
{ "decision": "reject", "rejectionCode": "blurry", "rejectionReason": "The numbers cannot be read." }
```

- `expiresOn` is needed when approving `national_id_front`, `driving_license_front` and `vehicle_license_front` (read it from the photo), and not allowed for the others. It must be after today, an expired document is rejected with `expired`.
- When approving `driving_license_front` you can also send `licenseCategory` to correct what the driver chose.
- `rejectionCode`: `blurry`, `expiry_unreadable`, `expired`, `name_mismatch`, `wrong_document`, `other`.
- A rejected photo does not reject the application. The driver gets an email and uploads a new one.

Errors: `ALREADY_REVIEWED`, `DOCUMENT_REPLACED` (the driver uploaded a newer photo, review that one), `WRONG_STATUS` (the application was not sent yet or is rejected)

### Approving or rejecting the driver

- `POST /admin/drivers/:id/approve` (optional `reason`): only when every photo is approved and the licenses are not expired. It also activates the vehicle and makes it the driver's current vehicle. The driver gets an email.
- `POST /admin/drivers/:id/reject` with `{ "reason": "..." }`: final, the driver cannot apply again. The driver gets an email with the reason.

Errors: `APPROVAL_INCOMPLETE` (has `missing`), `WRONG_STATUS` (only a `pending` application)

### Vehicles

- `PATCH /admin/vehicles/:id`: `maxPayloadKg`, `cargoLengthM`, `cargoWidthM`, `cargoHeightM`, if the vehicle license says something different.
- `POST /admin/vehicles/:id/activate`: for another vehicle of an approved driver, after its 6 photos are approved.
- `POST /admin/vehicles/:id/reject` with `{ "reason": "..." }`.

### Payout accounts

- `GET /admin/payout-accounts?status=pending`: current accounts with the full account number, of drivers and customers.
- `POST /admin/payout-accounts/:id/review`: `{ "decision": "approve" }` or `{ "decision": "reject", "rejectionCode": "name_mismatch", "rejectionReason": "..." }`. Codes: `name_mismatch`, `invalid_account`, `unsupported_bank`, `other`. The user gets an email when it is rejected.

### Shipments

- `GET /admin/shipments?status=active&search=mona&page=1`: 20 per page, newest first. Same `status` as the customer list. `search` is the shipment id or the customer name, email or phone. Returns `shipments` (each with `customerId`), `page`, `pageSize` and `total`.
- `GET /admin/shipments/:id`: returns `customer` (id, fullName, email, phone, rating) and `shipment`, the same shape the customer sees.
- The drop-offs of a grouped order are in this list too, each with its `groupId`.

### Grouped orders

- `GET /admin/shipment-groups?status=active&search=mona&page=1`: 20 per page, newest first. Same `status` as the customer list. `search` is the order id, the customer name, email or phone, or the driver name. Each order is the short shape of `GET /shipment-groups` plus `customer` (id, name) and `driver` (id, name, or null). A cancelled order shows the vehicle and total it had. Returns `groups`, `page`, `pageSize` and `total`.
- `GET /admin/shipment-groups/:id`: returns `customer` (id, fullName, email, phone), `group` (the same shape the customer sees, with each drop-off's `trip`) and `tracking` (the same as `GET /shipment-groups/:id/tracking`).
- Each drop-off has its own trip in `GET /admin/trips`, with `groupId`. Cancelling one of them before loading (`POST /admin/trips/:id/cancel`) cancels all the trips of the order, and the order goes back to searching for another driver.

### Wallet top-ups

- `GET /admin/topups?status=awaiting_verification&search=&page=1`: 20 per page. `status` is `awaiting_verification` (default, oldest first), `verified`, `rejected` or `all` (newest first). `search` is the top-up id, the transfer number or the customer name, email or phone. Each top-up is the shape above plus `customer` (id, fullName, email, phone). Returns `topups`, `page`, `pageSize` and `total`.
- `GET /admin/topups/:id`: one top-up, and `customer.balance` is the wallet balance now.
- `POST /admin/topups/:id/verify`: `{ "transferReference": "123456789012" }`, the number from the company account statement, not from the receipt. The money is added to the customer wallet. One transfer number can be used once only, also across driver debt payments.
- `POST /admin/topups/:id/reject`: `{ "reason": "The transfer did not arrive" }`. The customer gets an email with the reason.

Errors: `ALREADY_REVIEWED` (with `status`), `TRANSFER_USED`, `INVALID_INPUT`, `NOT_FOUND`

### Driver debt payments

Same as wallet top-ups, for the payments of `POST /driver/wallet/settlements`:

- `GET /admin/settlements?status=awaiting_verification&search=&page=1`: each one has `driver` (id, fullName, email, phone). Returns `settlements`, `page`, `pageSize` and `total`.
- `GET /admin/settlements/:id`: with `driver.balance` and `driver.debtLimit` now.
- `POST /admin/settlements/:id/verify`: `{ "transferReference": "..." }`. The amount is taken off the driver debt.
- `POST /admin/settlements/:id/reject`: `{ "reason": "..." }`. The driver gets an email with the reason.

Errors: `ALREADY_REVIEWED` (with `status`), `TRANSFER_USED`, `INVALID_INPUT`, `NOT_FOUND`

### Driver payouts

- `GET /admin/payouts?status=requested&search=&page=1`: 20 per page. `status` is `requested` (default, oldest first), `paid`, `rejected` or `all` (newest first). `search` is the id, the transfer number or the driver name, email or phone. Each one has `driver` (id, fullName, email, phone) and the full `account.accountNumber`. `account.usable` is false when the driver changed the account after the payout was made. Returns `payouts`, `page`, `pageSize` and `total`.
- `GET /admin/payouts/:id`: with `driver.balance` now.
- `POST /admin/payouts/:id/pay`: `{ "transferReference": "..." }` after sending the money. The amount leaves the driver wallet.
- `POST /admin/payouts/:id/reject`: `{ "reason": "..." }`. The balance does not change.
- `POST /admin/payouts/run`: `{ "driverId": "15" }` makes a payout now without waiting for the weekly day, for one driver, or for every driver when `driverId` is not sent. Returns `{ "created": 1 }`. Nothing is made for a driver who has no positive balance, no approved account, or a payout that still waits.

Errors: `ALREADY_REVIEWED` (with `status`), `BALANCE_TOO_LOW` (the balance is now less than the payout, with `balance` and `amount`: reject it and run again), `ACCOUNT_CHANGED` (reject it), `INVALID_INPUT`, `NOT_FOUND`

### Customer withdrawals

Same as driver payouts, for the requests of `POST /me/wallet/withdrawals`: `GET /admin/withdrawals`, `GET /admin/withdrawals/:id` (with `customer.balance`), `POST /admin/withdrawals/:id/pay` and `POST /admin/withdrawals/:id/reject`. Each one has `customer` instead of `driver`. There is no `run`.

### Wallets and corrections

`:kind` is `customers` or `drivers`, `:id` is the user id.

- `GET /admin/wallets/:kind/:id?page=1`: returns `owner` (id, fullName, email, phone), `wallet` (the shape the user sees), and `transactions`, `page`, `hasMore`.
- `POST /admin/wallets/:kind/:id/adjust`: `{ "amount": "-50.00", "reason": "Charged twice for shipment 12" }`. Adds a `manual_adjustment` line, plus or minus. `reason` is needed and the user sees it. Returns `201` with the wallet again.
- `PUT /admin/drivers/:id/debt-limit`: `{ "debtLimit": "3000.00" }` gives one driver his own limit, `null` puts him back on `defaultDebtLimit`. Returns the driver wallet.

Errors: `INVALID_INPUT`, `NOT_FOUND`

### Coupons

- `GET /admin/coupons?state=all&search=&page=1`: 20 per page, newest first. `state` is `active`, `scheduled` (not started), `expired`, `used_up`, `inactive` or `all`. `search` is part of the code. Returns `coupons`, `page`, `pageSize` and `total`.
- `POST /admin/coupons`: returns `201` with `{ "coupon": { ... } }`.

```json
{
  "code": "WASLA50", "discountType": "percent", "discountValue": "10", "maxDiscount": "50.00",
  "minOrderAmount": "300.00", "startsAt": "2026-12-01T00:00:00+02:00", "endsAt": "2026-12-31T23:59:00+02:00",
  "maxTotalUses": 100, "maxUsesPerCustomer": 1, "isActive": true
}
```

  - `code`: 3 to 30 letters, numbers, `-` or `_`. It is saved in capital letters and is the same in small letters.
  - `discountType`: `percent` (`discountValue` up to 100, and `maxDiscount` is the most it takes off) or `fixed` (`discountValue` is the amount, no `maxDiscount`).
  - Needed: `code`, `discountType`, `discountValue`, `endsAt`. `startsAt` is now if not sent, `minOrderAmount` is 0, `maxTotalUses` null is no limit, `maxUsesPerCustomer` is 1.
  - The discount is never the whole price: the customer pays at least 0.01.
  - The platform pays the discount: the driver earns on the price before it. On a cash trip the driver gets it back as `coupon_compensation` in his wallet.
- `GET /admin/coupons/:id`: with `lastUses` (the last 20: `customer`, `shipmentId`, `discountAmount`, `usedAt`, `cancelledAt`).
- `PATCH /admin/coupons/:id`: any of the fields above. After the first use, only `startsAt`, `endsAt`, `maxTotalUses`, `maxUsesPerCustomer` and `isActive` can change. There is no delete, set `isActive` to false.

Each coupon has the fields above plus `id`, `state`, `usedCount`, `totalDiscount` and `createdAt`.

Errors: `INVALID_INPUT`, `CODE_TAKEN`, `COUPON_IN_USE` (with `field`), `NOT_FOUND`

### Terms and privacy

- `GET /admin/policies`: all versions, newest first
- `POST /admin/policies`: `type` (`terms` or `privacy`), `contentAr`, `contentEn`. Makes a draft with the next version number.
- `PATCH /admin/policies/:id`: change the text of a draft
- `POST /admin/policies/:id/publish`: publish the draft

A draft is not shown to anyone. After publishing, the text cannot change (make a new version), and every customer and driver gets `needsPolicyAcceptance: true` until they accept it.

Errors: `DRAFT_EXISTS` (only one draft per type, the error has its `id`), `ALREADY_PUBLISHED`

### Trips

#### GET /admin/trips?status=active&search=&page=1

`status` is `active` (default), `finished` or `all`. `search` matches the trip number, the shipment number, or the driver's or customer's name or phone. 20 per page. Returns `trips`, `page`, `pageSize`, `total`:

```json
{ "id": "7", "status": "heading_to_pickup", "shipmentId": "12", "groupId": null, "fareAmount": "630.18",
  "driver": { "id": "15", "name": "Ahmed Ali" }, "customer": { "id": "9", "name": "Mariam Adel" },
  "plannedStartAt": "...", "startedAt": "...", "deliveredAt": null, "cancelledAt": null,
  "cancellationParty": null, "createdAt": "..." }
```

#### GET /admin/trips/:id

The trip as the driver sees it (see Driver trips), plus:

- `driver` (id, name, phone) and `vehicle`. The phones are always there for the admin.
- `isLateCancellation`, `cancellationFee`, `cancellationTicketId`, `finalCommission`, `finalDriverEarning` (the last two after delivery).
- `timeline`: every status change with `by` (`customer`, `driver`, `admin` or `system`) and `reason`.
- `path`: every location the driver sent during the trip, oldest first, for drawing the route.
- `tracking`: the same as `GET /shipments/:id/tracking`.
- `reviews`: the ratings of this trip (for a grouped trip, of the whole order), from both sides:

```json
{ "id": "31", "tripId": "7", "groupId": null, "from": "customer", "rating": 5, "vehicleRating": 4,
  "serviceRating": 5, "comment": "Very careful",
  "tags": [{ "id": "1", "code": "professional", "nameAr": "محترف", "nameEn": "Professional", "sentiment": "positive" }],
  "createdAt": "..." }
```

- `chat`: `{ "id": "12", "open": false, "closedAt": "...", "messagesCount": 4 }`, or `null` (no chat yet).
- `tickets`: the support tickets about this trip (for a grouped trip, the whole order): `id`, `category`, `priority`, `status`, `subject`, `role`, `createdAt`.

#### GET /admin/trips/:id/chat

The chat of the trip, read only, the same as `GET .../chat` in Chat (with `before` and `after`). `mine` is always `false`, use `from`. Reading it does not mark anything as read. For a grouped trip it is the chat of the whole order.

#### POST /admin/trips/:id/cancel

```json
{ "reason": "Driver not answering", "party": "driver", "ticketId": null }
```

`reason` is needed. `party` is who the cancellation is on (`platform` if not sent):

- `driver` or `platform` before loading: the shipment goes back to searching for another driver, not the same one.
- `customer` (the customer asked support to cancel): the shipment is cancelled, with the same late fee as when the customer cancels (only after the driver started).
- After loading, any party: the shipment is cancelled, and `ticketId` is needed: a ticket about this trip (or its grouped order) that is `resolved` with a `resolutionNote` and a `cargoOutcome` (see Support inbox). The ticket stays as the proof (`cancellationTicketId` on the trip).

A grouped order is cancelled as a whole, from any of its trips. The customer gets `searching_again` or `shipment_cancelled_by_admin`, and the driver `trip_cancelled_by_admin`.

Errors: `TICKET_REQUIRED`, `TICKET_NOT_RESOLVED`, `TRIP_FINISHED`, `INVALID_INPUT`

#### POST /admin/trips/:id/new-code

No body. When the driver entered 5 wrong codes, this makes a new code for the shipment and gives the driver 5 tries again. The customer sees the new code in `GET /shipments/:id`; tell them to share it with the recipient.

Errors: `CODE_NOT_LOCKED` (the trip is not at the drop-off, or it still has tries)

### Support inbox

#### GET /admin/tickets?status=active&category=&priority=&assignedTo=&search=&page=1

- `status`: `active` (open or waiting, the default), `open`, `waiting_user`, `resolved`, `closed` or `all`.
- `category`, `priority`: one value each.
- `assignedTo`: `me`, `none` or an admin id.
- `search`: ticket, trip or shipment number, the subject, or the user name or phone.

Open tickets first, then `high` priority, then the oldest. 20 per page with `total`. Each ticket is the same as in Support, plus `user` (`id`, `name`, `phone`), `assignedTo` (`id`, `name`) or `null`, `cargoOutcome`, and `unreadMessages` from the user.

#### GET /admin/tickets/:id

`{ ticket, messages }`. The ticket also has `user.email`, `user.language` (write to the user in this language) and `cancelledTripId` (a loaded trip that was cancelled with this ticket as proof, or `null`). The messages include the internal notes, each with `senderId`, `senderName` and `internal`. Opening it marks the user messages as read.

#### POST /admin/tickets

Support opens a ticket with a customer or a driver. The user gets a notification.

```json
{ "userId": "15", "role": "driver", "category": "account", "subject": "Your license", "text": "Please send the new photo",
  "tripId": null, "shipmentId": null, "priority": "normal" }
```

Returns `201` with `{ ticket, messages }`.

#### POST /admin/tickets/:id/messages

```json
{ "text": "We are checking it", "internal": false }
```

`internal: true` is a note for the admins only, the user does not see it and gets nothing. An answer to the user moves an `open` ticket to `waiting_user` and sends a notification. Returns `201` with `{ ticket, messages }`.

#### PUT /admin/tickets/:id/photo?internal=false&text=

A photo, like the user one.

#### PATCH /admin/tickets/:id

```json
{ "status": "resolved", "priority": "high", "assignedTo": "me", "resolutionNote": "The second payment was returned",
  "cargoOutcome": null }
```

Any of them. `assignedTo` is `me`, an admin id or `null`. A `safety` ticket stays `high`. `cargoOutcome` (`returned_to_sender`, `handed_to_recipient` or `other_documented`) is where a loaded cargo went, only for a ticket about a trip, with `status: "resolved"` and a `resolutionNote`. Resolving sends the user a notification. A `closed` ticket cannot change or take messages.

Errors: `TICKET_CLOSED`, `TICKET_LOCKED` (the proof of a cancelled loaded trip: only `closed`, `priority` and `assignedTo` can change), `INVALID_INPUT`, `NOT_FOUND`

### Disputes

#### GET /admin/disputes?status=active&priority=&assignedTo=&overdue=&search=&page=1

- `status`: `active` (open, awaiting_response or under_review, the default), one status, or `all`.
- `priority`: `low`, `medium` or `high`. `assignedTo`: `me`, `none` or an admin id.
- `overdue=true`: still waiting for the other side after `responseDueAt`.
- `search`: dispute, trip or shipment number, or the customer or driver name or phone.

Open ones first, then `high`, then the oldest. 20 per page with `total`. Each dispute is the same as in Disputes (with `mine: false`), plus `customer` and `driver` (`id`, `name`, `phone`, `language`), `priority`, `assignedTo`, `overdue` and `adminNotes`.

#### GET /admin/disputes/:id

`{ dispute, evidence, timeline, proof }`. `proof` is what happened on the trip:

```json
{
  "tripStatus": "delivered", "deliveredAt": "...", "cancelledAt": null, "cancellationParty": null,
  "cancellationFee": "0.00", "deliveryCodeVerifiedAt": "...", "deliveryCodeAttempts": 1,
  "photos": { "pickup": ["..."], "delivery": ["..."] },
  "payment": { "method": "wallet", "payer": "sender", "amount": "384.48", "status": "paid" },
  "refunds": [ { "amount": "20.00", "reasonType": "dispute", "fee": false, "disputeId": "4", "at": "..." } ],
  "refundable": "364.48"
}
```

`refundable` is the most that can still go back to the customer: the payment not given back yet, plus a late cancellation fee not given back yet.

#### PATCH /admin/disputes/:id

`{ "assignedTo": "me", "priority": "high", "status": "under_review" }`, any of them. `status` here is only `awaiting_response` or `under_review`, the end is `resolve`.

#### POST /admin/disputes/:id/events

```json
{ "type": "evidence_requested", "note": "Please send a photo of the wrapping" }
```

`type` is `evidence_requested` or `note_to_parties`. Both sides see it in the timeline and get a notification with the note. Write it in their language (`customer.language` and `driver.language`). Returns `201`.

#### POST /admin/disputes/:id/resolve

```json
{ "resolution": "split", "customerAmount": "20.00", "driverAmount": "0.00", "refundBorneBy": "driver",
  "adminNotes": "Leg broken, wrapping was thin" }
```

- `resolution`: `release_to_driver` (no refund), `refund_customer`, `split`, `no_financial_action` or `rejected`.
- `refund_customer` and `split` need `customerAmount` (at most `refundable`) and `refundBorneBy`: `driver` (taken from his wallet) or `platform`. `split` also needs `driverAmount` (what the driver keeps, for the record).
- A dispute opened by the driver is only `no_financial_action` or `rejected`.
- The money goes back to the customer wallet in the same step. Both sides get a notification. `adminNotes` stay for the admins.

Errors: `DISPUTE_CLOSED`, `INVALID_INPUT` (with `max` when the amount is too big), `NOT_FOUND`

The trip in `GET /admin/trips/:id` also has `disputes`: `id`, `status`, `reason`, `openedByDriver`, `createdAt`.

### Live map

#### GET /admin/map

The drivers to show on the live map: everyone online, and everyone in a running trip even if offline.

```json
{ "drivers": [ {
  "id": "15", "name": "Ahmed Ali", "phone": "+201055512345", "online": true, "signal": "live",
  "location": { "lat": 30.0561, "lng": 31.3301, "updatedAt": "..." },
  "vehicle": { "vehicleTypeId": "2", "plateNumber": "ABC 123" },
  "trip": { "id": "7", "status": "heading_to_pickup", "shipmentId": "12", "groupId": null }
} ] }
```

`signal` is `lost` when the driver sent nothing for `locationStaleSeconds`. `trip` is null when the driver is waiting for requests. In a grouped order `trip` is one of its trips and `groupId` is the order. Call it every 15 seconds.

## Too many tries

Some endpoints have a limit. When it is reached they return `429` with `TOO_MANY_REQUESTS` and `retryAfter` in seconds.

- `/auth/login`: 10 tries in 15 minutes for the same email from the same device
- `/auth/register`: 50 in an hour from the same device
- `/auth/resend-code` and `/auth/forgot-password`: 20 together in 15 minutes from the same device

## Login errors for all logged in requests

- `NOT_LOGGED_IN`: no token sent
- `TOKEN_EXPIRED`: refresh the token
- `INVALID_TOKEN`, `SESSION_ENDED`: go to login
- `ACCOUNT_SUSPENDED`: show a message
