# exsy 3.0 - the new look

Decided 10 Nov 2026. 3.0 brings Shajith's redesign prototype into the
working app. The prototype is a web page: `redesign-web/` on the branch
`prototype-green-vivid` (commit `ee20ddc`), in the look he kept, **vivid
green**. That branch is the reference for every screen below. Its fox, brand
marks and chart maths are copied from it when built.

What the app does stays the same. 3.0 changes how it looks, and adds the few
things the prototype shows that the app can't do yet (listed under
[New things to build](#new-things-to-build)). Analytics, planned as 2.3,
partly comes in with 3.0: the parts the prototype shows. The rest of
`docs/plan-2.1-analytics.md` follows in 3.1.

## Can the app look like this? Yes

Every effect in the prototype can be built in Flutter without new paid
services. Most need custom drawing rather than a ready-made library.

| In the prototype | In the app | Effort, risk |
|---|---|---|
| Moving soft colour blobs under ribbed glass (spending card, insight cards, account cards, profile card, biggest payment) | Blobs as radial gradients that fade out, drifting slowly; ribs as a painted pattern of fine light and dark lines | Medium. Animate only cards on screen, and stop when Android's "remove animations" is on. Watch battery and smoothness on the realme. |
| Frosted strips on coloured cards | Real background blur, on small strips only | Low. Blur is costly, so it's kept to strips. |
| Spending card with tabs cut into its top and bottom, side tab with the calendar | Custom shape clipping | Low |
| Area charts: glowing line, dashed marker, value bubble, drag to pick, dotted line for the month so far | Drawn by hand with touch handling, no chart library | Medium |
| "Where it went" ring that sweeps in, spending-pace arc | Drawn by hand | Low |
| Welcome cards as a tilted fan (drag, tap, dots) | Transforms with drag handling | Medium |
| "Continue with Google" swipe slider with the G knob | Custom slider | Low |
| Name with a moving gold shine ("Shajith") | Animated gradient mask | Low |
| Theme switch opening as a circle from the button | Circle reveal over the old screen | Medium, and optional |
| **The fox** (6 poses; bobs, blinks, waves, tail sways) | The prototype draws it in code, so it ports to a hand-drawn Flutter widget; no image files, no new library | The biggest single piece |
| Fonts: Space Grotesk (headings, numbers), Inter (text) | Bundled in the app (free OFL licence, ~1 MB); never downloaded | Low. Replaces Montserrat and Space Mono. |
| Lucide icons | Already used; a few more glyphs added (sun, moon, bell, share, flame, sliders) | Low |

## The look

### Brand
- The **X mark** and the angular **"eXsy" wordmark** replace the Slant e
  and the rounded wordmark. Source: `redesign-web/assets/x-mark.svg`,
  `wordmark.svg`.
- **App-drawer icon: the X alone, black on white** - as in Shajith's
  `Design concepts/Icons/X-1.png`, not green.
- **Inside the app: the "eXsy" wordmark** (header, sign-in, setup).
- Written text still says "exsy", in lowercase.
- Headers show the wordmark only. An X beside "eXsy" would repeat the X.

### Colours

Dark mode is the default; light mode is new. Each colour has a role, and
screens use roles, never raw colours.

| Role | Dark | Light |
|---|---|---|
| Page | `#09150C` with a soft green glow top-left | `#F1F5E8` |
| Card | `#14281A` | `#FFFFFF` |
| Card, raised | `#1D3624` | `#E6EEDA` |
| Card, highest | `#28462F` | `#DCE8CB` |
| Line | `rgba(190,235,150,.13)` | `rgba(13,36,16,.07)` |
| Text | `#F4F8E8` | `#0D2410` |
| Text, quiet | `#CCDABF` | `#3E5236` |
| Text, muted | `#A9BC9B` | `#566B4E` |
| Leaf green (main) | `#3B901A` | `#3B901A` |
| Yellow-green (highlight) | `#C9DB5A` | `#2A6E14` |
| Deep green | `#215817` | `#215817` |
| Active pill / button | `#F6F8E3` on `#0D2410` text | `#0D2410` on white text |
| Gold shine (name, +, switches, chart line, tooltips) | `#F3F9C4 → #CDE04C → #8FB22A → #E6F08F` | `#8CAE24 → #D9B24E → #8A6212 → #A9C32F` |

**Coloured cards.** There are no flat colour fills. A coloured card has a
base colour and three drifting blobs under ribbed glass:

| Card family | Dark: base, blob 1, blob 2, blob 3 | Used for |
|---|---|---|
| Leaf | `#215817` `#3B901A` `#6DB75C` `#FFF3C4` | Spending card, first insight card, SBI card, profile card, Welcome card 1 |
| Teal | `#0B4A4B` `#25A89C` `#137A76` `#CDF7EC` | Second account (IOB), Welcome card 2 |
| Gold | `#D9A528` `#FFE9A0` `#B07A12` `#FFF8DA` | Second insight card (dark text) |
| Pearl | `#FBF4E8` `#FFFFFF` `#C9DB5A` `#ADE185` | Third insight card, privacy note, Welcome card 3 (dark text) |
| Blend | `#194916` `#4FA82A` `#2E7C18` `#FFF3C4` | Month-vs-month comparison |

Light-mode values are in the prototype's `styles.css`; take them from
there.

**Category colours** are gradients, lighter in dark mode:

| Category | Dark | Light |
|---|---|---|
| Food | `#F3DDA0 → #B9CE3C` | `#B9CE3C → #5E7B14` |
| Groceries | `#ADE185 → #3B901A` | `#3B901A → #215817` |
| Bills | `#F9ECC7 → #CABF93` | `#CABF93 → #7A7550` |
| Transport | `#C2DDA0 → #6F9A45` | `#6F9A45 → #3E6A24` |
| Shopping | `#EBB89A → #C27B58` | `#C27B58 → #8A4A2D` |
| Entertainment | `#9FE0D0 → #2FA38E` | `#2FA38E → #17695A` |

### Shape, type, motion
- Corners: spending card 34 (inner 27), cards 24, rows 22, pills fully round.
- Big numbers in Space Grotesk with a small raised ₹. Everything else is Inter.
- Motion:
  - blobs drift slowly;
  - cards fade up as they appear;
  - the ring sweeps in;
  - the gold shine moves across the name;
  - the live dot pulses;
  - the X watermark on account cards wiggles, out of step between cards;
  - the fox bobs and blinks.

  All of it stops when the phone asks for no animations.
- Every text colour passes 4.5:1 contrast in both modes (checked in the
  prototype).

## Screens

For each screen: what it shows, and where today's app already has it.
Everything shown is the user's real data, not the prototype's samples.

### Bottom bar (all main screens)
- A dark pill holds Home, Insights, Accounts and Settings. The active tab is
  a light pill with its icon and label.
- A separate round **+** button in gold-green adds a payment by hand.
- The bar stays dark in light mode too.

### Header
- Wordmark on the left; the page title below it with the **space pill**
  (space switcher).
- Buttons on the right:
  - Home: **Tracking** status pill with a live dot, theme toggle, bell.
  - Insights: theme toggle, share.
  - Accounts: theme toggle, + (add an account).
  - Settings: theme toggle.
- No slogans or taglines under titles. Pages are named plainly: Home (date
  + "Good evening, Shajith."), Insights, Accounts, History, Settings.

### Home
1. Date + space pill, then "Good evening, *name*." with the name in the
   gold shine.
2. Banners, in the new style:
   - **needs a name** ("1 payment needs a name · ₹106 to UPI ••9921 · Name
     it", which opens that row);
   - the YES/NO card;
   - new-account banner;
   - permission banners.

   *(The needs-a-name banner is new - today the bell's message says it;
   the rest exist.)*
3. **Spending card**:
   - layout: month name in the top tab, "Day 4 of 30" in the bottom tab, the
     calendar side tab opening the spending calendar;
   - content: "Spent so far", the % against last month, and the total.

   Below it:
   - "<Month> so far ↗" (opens the month page);
   - the account line ("SBI ••42 · 23 payments");
   - Daily average and Out · In.

   *(Today's spend tile and calendar; the % against last month is new.)*
4. **Three insight cards**, swiped sideways:
   - "Food is down 22% this week. ₹2,140 vs ₹2,744 last week"
   - "Rahul K. sent you ₹1,500 on Monday. Money in · GPay"
   - "Saturday was your biggest day this week. ₹3,120 across 5 payments"

   *(New.)*
5. **At a glance**:
   - **D / W / M** area chart: "₹11,860 spent this week", the % against last
     week, today's bubble *(new)*;
   - **Spending pace** arc: "₹1,073 a day, this month · On pace for ₹32.2K",
     with last month's pace marked *(today's pace tile, redrawn)*;
   - **Where it went** ring *(exists)*;
   - **UPI moves**: count this month and today, on a green wave card
     *(today's UPI activity, redrawn)*.
6. **Recent activity**, last 7 days, grouped Today, Yesterday, weekday:
   - each row shows a category icon, name, category · time, and amount
     (money in in green);
   - a dot marks a payment that needs a name;
   - rows drop down in place with today's compact details: source logo,
     arrow, date-time, HISTORY, EDIT/ADD NOTE;
   - "See all" and "See all transactions" go to History.

### History
- Title with the count.
- Search: name, note, category, amount.
- **Filter chips** *(new)*: All, Paid, Received, Needs a name, then each
  category. A green scope chip shows a month or account it was opened for;
  tap it to clear.
- Month groups:
  - each month header sticks while scrolling and shows the count and money
    out;
  - payments are grouped by day under it;
  - each row opens in place with the full facts (amount, when, category,
    direction, source, account, status, note) and the original SMS or
    notification text, plus Edit details and Add note.

  *(All exists today except the chips.)*

### Insights
1. **Month by month** area chart *(today: bars)*:
   - tap or drag to pick a month; the month so far is dotted;
   - the picked month's total and its % against the month before;
   - below the chart: a "186 payments in October →" pill opening that
     month's History, then Received / A day / Payments.
2. **Month against the month before**, laid out like a boarding pass:
   "September ₹47.3K → October ₹44.9K, You spent ₹2,360 less". The current
   month is compared with the same days of the last one. *(New.)*
3. **By category**: gradient bars with % and count; a row opens that
   category's payments sheet. *(Exists.)*
4. **Biggest payment** of the month: name, category · app, date, amount, ↗
   to it in History. *(New.)*
5. "Open <month> history".

### Accounts (the Cards tab, renamed)
- **Account cards**, swiped sideways, each in its own colour with a
  drifting X watermark. Each card shows:
  - bank badge, "SBI / UPI", the bank's full name;
  - **Primary** or Linked chip;
  - masked number;
  - a frosted strip with spent this month, payment count, and ↗ to History
    for that account.

  The last card is "Add a bank account". Page dots sit under the cards.
- **This account** for the card in front: spent, received, payment count.
- **Sources** for that account: GPay reader, bank SMS and each UPI app, each
  with "last caught" time and a switch. *(New; see decisions below.)*
- Privacy note: "Only payment messages are read…"
- Manage accounts opens Spaces & accounts.

### Settings
- **Profile card**:
  - initial, name, masked Gmail · Google, version chip;
  - a frosted strip with "Last backup 2 h ago · 184 KB" and **Back up**.

  *(Exists.)*
- **Catching payments**: Bank SMS, UPI app notifications, Run in background,
  GPay payment reader, as switches. Android doesn't let an app turn these on
  itself, so a switch shows the real state and tapping it opens the right
  Android setting.
- **Your data**:
  - Spaces & accounts;
  - Import a statement;
  - **Backup lock** as a Google's / exsy's switch with one line explaining
    it. Choosing exsy's lock goes through today's spare-code steps.
- **Appearance**: Dark / Light *(new)*.
- Sign out, then the fine print: "exsy 3.0 · your payments never leave your
  phone and your own Drive".

### Sign-in and setup
1. **Welcome**:
   - a tilted fan of three cards: "Every UPI payment, caught", "Backed up to
     your Drive", "Split into spaces";
   - "Welcome to exsy", one line on what happens to the data;
   - the fox waving;
   - the **Continue with Google** swipe slider;
   - "No exsy servers. Your payments live only on your phone and in your
     Drive."
2. Checking your Drive (fox with a cloud). A backup restores, or asks for
   the spare code as today.
3. A new user picks the **backup lock** (today's screen, restyled; the
   prototype doesn't have it).
4. Step 1 of 3, "Let's find your accounts": Allow SMS / Skip (fox with a
   phone). Then reading SMS.
5. Step 2 of 3, "Which ones are yours?": ticks, alert counts, add by hand
   (fox with a clipboard).
6. Step 3 of 3, "One space, or a few?": space names, one space per account
   (fox with boxes). Then setting up.
7. **You're all set** (fox cheering), then Home.

### The add / edit sheet
- One sheet for three jobs:
  - **+** (Paid/Received, amount, name, category, note);
  - **Edit details** (name, category chips, note);
  - **Add note**.
- Escape, tapping outside, or X closes it.

### Screens the prototype doesn't have
These keep today's content and get the new look:
- month page;
- spending calendar;
- statement import;
- spaces screen and space switcher;
- add-account sheet;
- category sheet;
- lock choice, spare-code popup and Backup lock screen;
- the spare-code step at sign-in;
- sign-out sheet.

## Rules that don't change

- **Records stay as recorded.** The prototype's Edit details lets every name
  be changed; 3.0 doesn't. The name field appears only where today's app
  allows it: a payment with no name ("Needs a name") or one added by hand.
  There is still no delete.
- **YES/NO only when exsy saw nothing** after a payment's PIN screen.
- **No popups that appear on their own.** Details drop down in place; the
  category sheet and the add/edit sheet open only when tapped.
- **No slogans.**
- The app's name is "exsy", in lowercase.

## New things to build

Beyond the look, these need new logic. All are worked out on the phone from
the payments exsy already has.

1. This week against last week, per category (Home's first insight card).
2. Latest money in from a person (second card).
3. Biggest day this week (third card).
4. Day, week and month series for the At a glance chart, with the % against
   the period before.
5. Month against the same days of the month before (spending card %,
   Insights comparison).
6. Biggest payment of a month.
7. Per-account totals: spent, received, payment count.
8. Per-account sources with "last caught", from the capture log.
9. The "Tracking" pill: on when SMS, notifications and the GPay reader are
   all working; tapping it shows which one isn't.
10. Light mode, and remembering the choice.
11. History filter chips.

## Decisions to make while building

Each has a default, so building doesn't stop:

- **Bell on Home.** The prototype has no notifications page. Default: leave
  the bell out until there's something to show.
- **Share on Insights.** Default: share a picture of the month card, made on
  the phone. Nothing is uploaded.
- **Source switches on Accounts.** Default: the switch stops exsy using that
  source for that account (e.g. ignore PhonePe's alerts). Permissions stay
  in Settings.
- **Primary account.** Default: the account UPI apps' money-in is filed
  under (today's "receiving account"), and changeable there.
- **Theme.** Default: follow the phone's dark/light setting until the user
  picks one.
- **The fox:** its name, and whether it appears outside setup (e.g. empty
  screens). Default: setup only.

## Not carried over from the prototype

- The lab bar, phone frame, sample numbers and old palettes in `versions/`.
- A prototype glitch: closed sheets peek over the bottom of the Welcome
  screen.

## How it's built

3.0 is one version, built in steps. Each step installs on the phone (3.0
builds 11, 12, …) and is tried before the next starts:

1. **Foundation:**
   - colour roles for dark and light;
   - fonts, brand marks and app icon;
   - shared parts: coloured cards with blobs and ribs, frosted strips,
     pills, switches, the bottom bar and the + button.
2. **Home.**
3. **History** and the add/edit sheet.
4. **Insights.**
5. **Accounts.**
6. **Settings.**
7. **Sign-in, setup and the fox.**
8. **Finishing pass:**
   - light mode on every screen, including the screens the prototype doesn't
     have;
   - smoothness and battery on the realme;
   - "remove animations" respected.

Tests are updated as screens change, and each step is checked on the phone
with screenshots in `field-data/`. The version log gets one 3.0 row,
filled in as the steps land.
