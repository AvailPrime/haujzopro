# Haujzo Pro — Google Play Store Listing & Compliance Kit

**Application Name:** `Haujzo Pro`  
**Package ID (`applicationId`):** `com.haujzopro.app`  
**Version:** `1.0.0+1` (`versionCode: 1`, `versionName: 1.0.0`)  
**Target SDK / Compile SDK:** `36` (Android 16+)  
**Firebase Project:** `trucks-9ba6d`  

---

## 1. Release Signing & Keystore Credentials

Following the exact architecture used in `avail_Ecommerce_App`:
* **Keystore Path:** `android/app/upload-keystore.jks`
* **Properties File:** `android/key.properties`
* **Key Alias:** `upload`
* **Store / Key Password:** `Haujzo@AdminPro2026`
* **Upload Certificate Fingerprints (Register in Firebase Console > Project Settings > Android App `com.haujzopro.app`):**
  * **SHA-1:** `07:92:83:F6:92:C2:38:57:30:B5:4C:30:DA:26:A9:92:65:3D:C5:B0`
  * **SHA-256:** `B3:87:AF:DA:5E:92:AD:21:DF:98:29:75:0A:57:31:EC:17:F6:CC:CA:CC:6A:88:F4:9D:A7:FB:6E:F8:51:0C:47`

> **Important:** After Google Play App Signing is enabled in Play Console, also copy the **App signing key certificate (SHA-1 & SHA-256)** from **Play Console > Setup > App signing** into Firebase Console and Google Cloud Console (for Google Maps Android SDK restrictions and Firebase App Check Play Integrity).

### Build Command for Play Store Upload (`.aab`)
```powershell
flutter build appbundle --release
```
The signed Android App Bundle will be generated at:
`build/app/outputs/bundle/release/app-release.aab`

---

## 2. Store Listing Copy (Play Console > Grow > Store presence > Main store listing)

### App Name (Max 30 characters)
```text
Haujzo Pro: Truck Driver App
```
*(28 characters — or simply `Haujzo Pro`)*

### Short Description (Max 80 characters)
```text
Commercial truck dispatch, 3D freight navigation & instant driver payouts.
```
*(75 characters)*

### Full Description (Max 4000 characters)
```text
Haujzo Pro is the official commercial driver and fleet carrier dispatch platform for the Haujzo Logistics Ecosystem. Built for independent owner-operators, corporate haulage fleets, and company roster drivers, Haujzo Pro connects verified commercial trucks with live freight bookings, transparent distance-tiered rates, 3D voice navigation, and fast digital payouts.

WHY DRIVE & HAUL WITH HAUJZO PRO?

• On-Demand Freight & Direct Dispatch
Receive live commercial truck bookings matched to your vehicle category, tonnage capacity, and GPS proximity—from cargo vans and flatbed trucks to box trucks, tippers, and heavy-duty 20ft/40ft container trailers.

• Guaranteed Upfront Rates & Transparent Earnings
View the exact route distance, gross freight fare, distance-tiered platform commission, and your net driver payout before accepting any trip. Zero hidden deductions.

• Built-In 3D Voice Navigation & Multi-Engine Routing
Navigate pickup, intermediate waypoints, and dropoff terminals with turn-by-turn voice-guided 3D navigation, live traffic corridors, geofenced arrival verification, or one-tap handoff to Google Maps and Waze.

• Corporate Fleet & Roster Driver Management
Register as an Independent Driver or a Corporate Fleet Carrier. Fleet Managers can register multiple trucks, onboard company roster drivers with secure Phone + PIN login, assign or reassign loads, and monitor live fleet telematics from a single dashboard.

• Real-Time Trip Chat & Voice Notes
Coordinate seamlessly with cargo shippers using in-app messaging, instant voice notes, cargo inspection photos, and one-tap phone or WhatsApp contact.

• Instant Digital Settlements & Official PDF Receipts
Receive online freight payouts straight to your Mobile Money wallet or settle Cash-on-Delivery (COD) platform commissions securely via Paystack. Every completed delivery automatically generates an Official Freight Delivery Receipt PDF for your records.

• Verified & Secure Operations
Protected by Didit biometric KYC/KYB verification and 24/7 Haujzo Portal Dispatch Support to ensure safe, legitimate cargo loads for every driver and carrier.

Download Haujzo Pro today, complete your driver or fleet verification, and start moving freight smarter, faster, and fairer.
```

---

## 3. Public Policy & Account Deletion URLs (Play Console > App content)

Static public HTML pages are included in `web/` and automatically deployed to your Firebase Hosting site (`https://pro-haujzo.web.app`):

* **Privacy Policy URL:** `https://pro-haujzo.web.app/privacy-policy.html`
* **Terms of Service URL:** `https://pro-haujzo.web.app/terms-of-service.html`
* **Account & Data Deletion URL:** `https://pro-haujzo.web.app/account-deletion.html`

*(Note: Users permanently delete their account immediately inside the app via **Profile > Settings > Delete Account** once they pass the Pre-Deletion Clearance Check).*

---

## 4. Google Play "App Content" Declarations Answers

### A. Permissions Hygiene — Foreground Precise Location (`ACCESS_FINE_LOCATION`)
* **`ACCESS_FINE_LOCATION` & `ACCESS_COARSE_LOCATION` (Kept):** Used **only while the app is open/in use** for real-time freight matching, turn-by-turn route navigation, pickup/dropoff geofence arrival verification, and live shipper delivery tracking.
* **`ACCESS_BACKGROUND_LOCATION` (Not Declared):** Not declared in `AndroidManifest.xml`, so you must **NOT** declare background location access in Google Play Console.
* **In-App Location Disclosure:** Implemented via `DriverDashboardController.showLocationAccessDisclosure()` (displayed before requesting Android location permission on both Dashboard startup and Navigation & Telematics Settings) and documented in `PrivacyPolicyScreen` / `web/privacy-policy.html`.

#### Google Play Console Declaration Form (`android.permission.ACCESS_FINE_LOCATION`)
In **Play Console > App content > Location permissions**, complete the form as follows:

1. **User-facing features** — Select these checkboxes:
   * **`Navigation`**
   * **`Live tracking`**
   * **`Geofencing (area-specific actions)`**
   * **`Search nearby`**
2. **Precise location reason** *(Copy & paste — under 4,000 characters)*:
```text
Haujzo Pro is a commercial truck driver dispatch, navigation, and freight delivery platform. Precise foreground location (ACCESS_FINE_LOCATION) while the app is in use is essential for four core user-facing driver workflows that cannot function with approximate location (ACCESS_COARSE_LOCATION), which only provides ~2–3 km city-block accuracy:

1. Turn-by-Turn Freight Navigation (Navigation): Commercial truck drivers rely on our built-in 3D voice-guided navigation cockpit to drive to exact industrial warehouses, loading bays, ports, and drop-off terminals. This requires street-level GPS coordinates, real-time vehicle speed, heading/bearing alignment, and road-snapped rerouting (4–5 meter distance updates). Approximate location (~2 km radius) cannot place a truck on the correct highway lane, road intersection, or terminal entrance.

2. Real-Time Shipper & Fleet Tracking (Live tracking): While a driver is online or actively hauling cargo, Haujzo Pro streams the truck's live GPS position and heading to the booking shipper (Haujzo Shipper app) and the driver's Corporate Fleet Manager so they can monitor exact transit progress, prepare dock personnel, and receive accurate arrival ETAs. Approximate location causes multi-kilometer map jumps and unusable ETAs.

3. Pickup & Drop-Off Geofence Proof of Arrival/Delivery (Geofencing): To prevent fraudulent trip completions and verify commercial loading/offloading dwell times (demurrage), Haujzo Pro enforces strict server-validated geofences around exact pickup and drop-off coordinates (default 500 meters, configurable down to 50 meters). With ACCESS_COARSE_LOCATION (1–3 km inaccuracy), legitimate drivers physically inside a warehouse or port terminal would be falsely blocked from marking "Arrived at Pickup" or "Complete Delivery".

4. Nearby Freight Dispatch Matching (Search nearby): Online commercial drivers are matched to available truck bookings based on exact GPS proximity and road distance to pickup sites so dispatch estimates and arrival times are accurate.

Note on Target SDK & Location Scope: Haujzo Pro currently targets Android 16 (API level 36, not API 37). Even on newer Android versions, a one-time Location Button would be insufficient because commercial truck navigation, live shipper route tracking, and continuous arrival geofence monitoring require uninterrupted foreground GPS updates throughout an active freight haul while the driver keeps their hands on the wheel. ACCESS_BACKGROUND_LOCATION is not requested; location collection runs strictly in the foreground while the driver is online or executing an active trip and stops immediately when the driver goes offline.
```

### B. App Access (Login Credentials for Google Play Reviewers)
Provide Google Play reviewers with test credentials in **Play Console > App content > App access**:
1. **Option 1 — Independent Driver Login (Email & Password):**
   * Provide a pre-verified test driver email & password from Firebase Auth (`trucks-9ba6d`) where `diditVerified: true` and `adminApprovalStatus: "approved"`.
2. **Option 2 — Company Roster Driver Login (Phone + PIN):**
   * Select the **"Company Driver (Phone + PIN)"** tab on the Sign-In screen and enter a test roster driver phone number and 4-digit PIN.

### C. Data Safety Questionnaire Summary
| Data Category | Data Type | Collected | Shared | Purpose |
| :--- | :--- | :--- | :--- | :--- |
| **Location** | Precise & Approximate Location | Yes (Foreground while Online/In-Trip) | Yes (With booking Shipper & Fleet Manager) | App functionality (Freight dispatch, live tracking, navigation, geofence POD) |
| **Personal Info** | Name, Email, Phone Number, Address, National ID / CDL Number | Yes | Yes (Name, phone & truck plate shown to matched Shipper) | Account management, KYC/KYB compliance, fraud prevention |
| **Financial Info** | Mobile Money payout wallet number, transaction/commission history | Yes | Yes (Paystack payment processor) | App functionality (Driver payouts & commission settlement) |
| **Photos & Videos** | Profile photo, cargo inspection photos, ID document scans | Yes | Yes (Didit KYC & trip chat participants) | App functionality, identity verification |
| **Audio Files** | In-app trip chat voice notes | Yes | Yes (Matched Shipper in trip chat) | App functionality (Driver-Shipper communication) |
| **App Info & Performance** | Crash logs & diagnostics (Firebase Crashlytics) | Yes | No | Analytics, stability & bug fixing |
| **Device or Other IDs** | FCM Push Notification Token | Yes | No | App functionality (Dispatch alerts) |

* **Is data encrypted in transit?** Yes (HTTPS / TLS via Firebase, Paystack, and Didit).
* **Do you provide a way for users to request that their data is deleted?** Yes (In-app `Profile > Settings > Account & Data Deletion` and `https://pro-haujzo.web.app/account-deletion.html`).

### D. Other App Content Declarations
* **Ads:** No, the app does not contain ads.
* **Target Audience:** `18 and over` (Commercial truck drivers and logistics operators).
* **Content Rating (IARC):** Utility / Business / Productivity — No violence, mature content, or unrestricted user-generated public feeds.
* **Government Apps / Financial Features:** Not a government app; financial features are limited to receiving driver freight earnings and paying platform commissions via Paystack.

---

## 5. Graphic Assets Checklist for Play Console
* **High-Res App Icon:** 512 × 512 px, 32-bit PNG (use `web/icons/Icon-512.png` or `assets/logos/launch_logo.png` resized to 512×512).
* **Feature Graphic:** 1024 × 500 px PNG/JPEG (Haujzo Navy `#122F51` & Freight Orange `#FF6200` branding with tagline *"Moving Freight Smarter, Faster & Fairer"*).
* **Phone Screenshots (2 to 8 required, 9:16 portrait):**
  1. Live Driver Map Dashboard & Online Dispatch Radar
  2. Incoming Freight Job Card with Upfront Fare & Net Payout
  3. 3D Turn-by-Turn Voice Navigation & Geofence Progress
  4. Driver Earnings, Commission Ledger & Official PDF Delivery Receipt
  5. Corporate Fleet Manager Hub (Trucks & Roster Drivers)
