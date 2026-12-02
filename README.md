<p align="center"><img src="docs/img/banner.svg" alt="exsy - every UPI payment, recorded" width="100%"></p>

<p align="center"><sub>This is the public showcase copy of exsy. Personal details, real messages, notes and keys are left out; names and account numbers in the tests are made up.</sub></p>

<p align="center"><b>exsy</b> is a private expense tracker for Android that records your UPI payments on its own.<br>It reads what your phone already receives - bank SMS, UPI app notifications, GPay's payment screen - keeps it on the phone,<br>and backs it up to <b>your own Google Drive</b>. No servers, no ads, no account of its own.</p>

<table align="center">
  <tr>
    <td><img src="docs/screens/welcome.jpg" width="170" alt="Welcome"></td>
    <td><img src="docs/screens/home.jpg" width="170" alt="Home"></td>
    <td><img src="docs/screens/add.jpg" width="170" alt="Add a payment"></td>
    <td><img src="docs/screens/insights.jpg" width="170" alt="Insights"></td>
    <td><img src="docs/screens/accounts.jpg" width="170" alt="Accounts"></td>
  </tr>
  <tr align="center"><td>Welcome</td><td>Home</td><td>Add</td><td>Insights</td><td>Accounts</td></tr>
</table>

<p align="center"><sub>Screens come from the web edition of exsy (<a href="https://github.com/Mohammed-Shajith/exsy-lite">exsy-lite</a>, for iPhone), which shares the Android app's design. Sample data only.</sub></p>

---

## Why it exists

UPI makes paying effortless and remembering where the money went hard. Existing trackers either ask you to type every payment, or read your messages and send them to a company's server. exsy does neither: it **captures payments automatically** and **keeps the data where only you can reach it**.

## Meet the fox

<table align="center">
  <tr>
    <td align="center"><img src="docs/img/fox-phone.svg" width="130" alt=""><br><b>Catch it</b><br><sub>Bank SMS, UPI app alerts<br>and GPay's payment screen.</sub></td>
    <td align="center"><img src="docs/img/fox-check.svg" width="130" alt=""><br><b>Trust it</b><br><sub>One record per payment,<br>however many places it shows up.</sub></td>
    <td align="center"><img src="docs/img/fox-boxes.svg" width="130" alt=""><br><b>Split it</b><br><sub>Spaces keep Personal<br>and Shop apart.</sub></td>
    <td align="center"><img src="docs/img/fox-cloud.svg" width="130" alt=""><br><b>Keep it</b><br><sub>Backed up to your own Drive,<br>optionally locked with your own code.</sub></td>
  </tr>
</table>

---

## What it does

### Catches payments on its own

| Source | What exsy does with it |
|---|---|
| **Bank SMS** | Reads alerts from 16 banks' official sender IDs (SBI, HDFC, ICICI, Axis, Kotak, IDFC First, IndusInd, Yes Bank, PNB, Bank of Baroda, Bank of India, Canara, Union Bank, IOB, Federal, AU Bank). A message counts only if it comes from a business sender, uses a completed debit/credit verb, and names one of *your* masked accounts. OTPs, offers, reminders, failed payments and personal messages are rejected. |
| **UPI app notifications** | Money you *receive* in about twenty UPI apps (GPay, PhonePe, Paytm, BHIM, Navi, CRED, Amazon Pay, ...). Cashback, loan and "request" notifications are rejected outright. Some alerts name the bank and account (BHIM does), which exsy uses to find your account. |
| **GPay's payment screen** | An Android accessibility service watches GPay's PIN screen, then what follows. A hidden success screen that lasts 3 seconds or more means the payment went through; a failure screen means it didn't; backing out means it was cancelled. Only GPay, only that screen. |
| **GPay's history and receipts** | Reading the history list, a payment's details page or its chat fills in what was missed - exact time, UPI reference, payee. |

- **One payment, one record.** The same payment can arrive as an SMS, a second copy of that SMS from another sender ID, a notification and a screen. exsy recognises them (UPI reference, amount, time window) and merges them into a single record instead of counting twice.
- **No questions unless needed.** A payment is recorded from evidence. Only when exsy saw nothing after the PIN screen does it ask "did it go through?"
- **Finds your bank accounts.** On first run it reads the last month of SMS, lists the accounts it found, and lets you tick the ones to track. It handles banks that show only two digits (IOB's `a/c XXXXX54`), matches `54` with `8454`, learns accounts from UPI app alerts (asking first), and never drops a payment just because no account is set yet.
- **Survives the phone.** Capture runs in a separate process with its own small database, so nothing caught is lost if the system kills the app. Every message seen and what became of it goes in a capture log.

### Spaces

One sign-in, several sets of records: *Personal*, *Shop*, *Family*. Each bank account lives in one space; the switcher in the header changes what's on screen.

### Screens

- **Home** - a greeting, banners for anything that needs you, the month's spending card (with a calendar), swipeable insight cards ("Food is down 22% this week"), an *At a glance* section (day / week / month chart, spending pace, where it went, UPI moves) and the last seven days of payments.
- **History** - every payment, searchable by name, note, category or amount, with filter chips; grouped by month and day; each row opens to the full facts and the original message.
- **Insights** - six months as a chart you can drag, the month against the month before, spending by category, the biggest payment.
- **Accounts** - swipeable account cards, what each spent and received this month, and where its payments are caught from.
- **Settings** - profile and backup, what exsy is allowed to catch, spaces, statement import, backup lock, theme.
- **Notes** - say what a payment was for ("soap and shampoo for a friend"). Captured payee names stay exactly as recorded and can't be edited; there is no delete button, so the month's total always adds up.
- **Light and dark** - light by default, switchable in one tap.

### Your data stays yours

- **On the phone:** a SQLite database in the app's private storage.
- **In your Drive:** a gzipped JSON backup in a hidden *app data* folder that only exsy can open. exsy asks Google for one permission, `drive.appdata`, which cannot see any other file.
- **Backup timing:** about 45 seconds after a change, when the app is left, and on demand. An empty phone never overwrites a backup that has payments.
- **Restore:** sign in on any phone and everything comes back - payments, spaces, accounts, notes. Reinstalling needs nothing extra.
- **Two ways to lock the backup:**
  1. **Google's lock** (default): kept like your other Drive files.
  2. **exsy's own lock:** the backup is encrypted on the phone with **AES-256-GCM**; the data key is wrapped by a spare code through **Argon2id** (19 MiB, 2 passes). The code is either exsy-made (25 characters, no look-alikes) or one you choose (checked for strength). Nobody - not exsy, not Google - can read the backup without it. The key lives in Android Block Store, so the same phone, or one restored from a Google backup, opens it without asking.
- **Sign out** backs up first, then removes everything from the phone.

---

## How it works

```
 Android (Kotlin)                          Flutter (Dart)
┌──────────────────────────────┐          ┌─────────────────────────────────────────┐
│ SmsReceiver                  │          │ CaptureProcessor  - turns items into     │
│ NotificationCaptureService   │──inbox──▶│   payments, merges duplicates, settles   │
│ PaymentScreenReader          │ (SQLite) │   started payments by what was seen next │
│   (accessibility, GPay only) │          │ SmsCapture / AccountsService             │
│ CaptureFilters (drops chatter│          │ TransactionRepository  -> Drift (SQLite) │
│   before storing anything)   │          │ BackupService  -> Drive appDataFolder    │
│ KeySafe (Block Store)        │          │ Riverpod providers -> screens            │
└──────────────────────────────┘          └─────────────────────────────────────────┘
        separate :capture process                       main process
```

- The Android side only *collects*: it filters (business senders only, UPI apps only, GPay's screens only), writes what remains to a small inbox database, and acknowledges nothing until Flutter has handled it. If Flutter dies midway, the item is retried.
- The Dart side decides: parse, match to an account, de-duplicate, record, and keep a log of the outcome.
- GPay's success screen is flagged secure and reads as blank, so the "paid" decision comes from the *timing* of what follows the PIN screen, not from reading the success text.

## Design

The look comes from a hand-built prototype: a vivid-green palette, ribbed-glass cards with slowly drifting colour blobs, an area chart you can scrub, a fox mascot drawn in code, and a bottom bar whose open tab stretches to show its name.

- **Fonts:** Space Grotesk (headings and numbers) and Inter (text), both SIL OFL, cut to the weights used.
- **Motion:** blobs, the gold shine on the greeting and the live dot share one slow clock (about 20 updates a second, off when the app is in the background or Android's "remove animations" is on). Charts draw themselves once, the first time they're seen.
- **Touch:** nothing floating over a page may swallow its touches - the calendar popover fades on any touch outside it and lets that touch through.

## Built with

| | |
|---|---|
| App | Flutter 3.47, Dart, Riverpod 3 |
| Local data | Drift (SQLite) |
| Android capture | Kotlin: SMS receiver, notification listener, accessibility service, content provider |
| Sign-in and backup | Google Sign-In (Credential Manager), Google Drive REST (`appDataFolder`) |
| Crypto | `cryptography` (AES-256-GCM, Argon2id), Android Block Store |
| Tests | 170+ Flutter tests, plus Kotlin unit tests |

## Tests

```
cd mobile
flutter test
```

The tests cover the message parsers (including each bank's wording), duplicate merging across SMS, notification and screen, the after-PIN timing rules, account discovery, the backup file and its encryption (with an in-memory Drive), the home numbers, and the bottom bar's animation. Message text in them is modelled on real alerts, with names, numbers and references replaced.

Payments were also checked on real phones: ₹1 test payments, named in order, each logged with what was expected and what happened.

## Run your own

You need Flutter, an Android phone or emulator, and your own Google Cloud project:

1. Create an OAuth **web client** and an OAuth **Android client** (package `com.shajith.exsy`, your debug certificate's SHA-1). Enable the **Google Drive API**; the only scope is `https://www.googleapis.com/auth/drive.appdata`.
2. Put the web client's ID in `mobile/lib/core/config/google_config.dart` (`googleServerClientId`).
3. Then:

```
cd mobile
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter run
```

Reading SMS and notifications, and the accessibility service, are sensitive permissions. Android blocks them for apps installed from a file unless you allow *restricted settings* (App info, then the menu, then *Allow restricted settings*), and Google Play Protect in India may block such installs.

## How it grew

| Version | What changed |
|---|---|
| 1.0 | Capture rebuilt to survive the phone; GPay payments recorded; capture log |
| 1.1 | Payments recorded from what GPay shows after the PIN, with far fewer questions |
| 1.2 - 1.3 | Home for the last 7 days, History, notes, month insights, one source icon per payment |
| 2.0 | Google sign-in and a backup to the user's own Drive; restore on any phone |
| 2.1 | Choose the lock: Google's, or exsy's own with a spare code |
| 2.2 | A new user's accounts are found (two-digit banks, UPI alerts); nothing is ever dropped |
| 3.0 | The new look, light and dark, the fox, the animated bottom bar |

The first version had a small FastAPI and PostgreSQL server. It was retired in 2.0 when sign-in and backup moved to the user's Drive; the app no longer uses any server.

## More

- Privacy policy and home page: https://mohammed-shajith.github.io/exsy-site/
- The iPhone edition: https://github.com/Mohammed-Shajith/exsy-lite
- Planning notes: [`docs/plan-3.0-new-look.md`](docs/plan-3.0-new-look.md), [`docs/plan-2.1-analytics.md`](docs/plan-2.1-analytics.md)

Shared to show the work; no licence is granted for reuse.

<p align="center"><img src="docs/img/fox-cheer.svg" width="110" alt="The exsy fox cheering"></p>
