# exsy 2.1 - analytics plan

Proposed 1 Nov 2026. 2.0 (Google sign-in, encrypted Drive backup, more
UPI apps) comes first; this is what 2.1 adds on top. Everything here is
worked out on the phone from the transactions exsy already has - nothing
new leaves the phone.

## What people say about apps like exsy

Read from the Play Store (Nov 2026), product write-ups and reviews.
Reddit was blocked to the browser used, and Instagram and TikTok need a
sign-in, so their trends come from news coverage of them.

**What breaks trust - the core has to be right first**
- axio (formerly Walnut, 1 crore+ downloads, the best-known SMS tracker
  in India): recent reviews say transactions "captured twice or sometimes
  even 5 times", payments from a bank not detected since a date, balances
  that don't move when spending does, export broken. It also pushes
  loans inside the tracker.
- Money Manager (Realbyte): a user lost a year of notes to a bug.
- General reviews of expense apps: data lost when changing phones, and no
  sync between devices.

exsy already answers most of these: one record per payment however many
places it shows up, a capture log for every message, and (2.0) the
encrypted Drive backup. Keep it free of loans and ads.

**What users ask for**
- Cashew (4.9★, open source, the closest in spirit to exsy): reading
  transaction messages automatically; tags across categories ("#Amazon",
  "#KashmirTrip"); tracking money lent to or paid for by a friend; a
  family mode.
- Money Manager: summaries for any date range, several months, or a
  whole year - not only month by month.
- Monarch and Copilot (US): recurring bills and subscriptions found
  automatically, with what's coming up this month.
- Fold (India, account aggregator based): "perpetual financial
  awareness" - seeing spending while the decision is still open, not at
  month end.
- Cleo's "Money Rewind" and Snoop's year in review: a "Wrapped" for money.
- TikTok trends: no-spend challenges, "loud budgeting" (saying the budget
  out loud), cash stuffing (an envelope per purpose).

## Proposed for 2.1

In order of value for the effort. Each works with exsy's data as it is.

1. **This time last month.** On Home: "₹420 less than by this day in
   October". On Insights, each category against your usual (the average
   of the last three months): "Food is 40% above usual". Builds on 1.2's
   month panel.
2. **Where it goes, by payee.** Top merchants and people for a month or
   range: "Corner store - 6 payments, ₹410". Nicknames used.
3. **People ledger.** Per person: sent, received, the difference -
   "Vikram: you sent ₹153, got back ₹6". Covers the "friend paid for me"
   request without a separate loans feature.
4. **Recurring payments and subscriptions.** Same payee, similar amount,
   regular gap (Jio ₹349 a month, rent, Google One): listed with when the
   next one is due and what they add up to each month. No reminders that
   pop up on their own - a quiet line on Home.
5. **Small payments add up.** Payments under ₹100 (tea, snacks, auto):
   "52 small payments, ₹1,240 this month". Very Indian-UPI, and the thing
   nobody notices.
6. **Any period.** Custom range, several months, a whole year, for every
   view above.
7. **Tags from notes.** A "#goatrip" in a payment's note (notes arrived in
   1.2) groups it across categories, with its own total.
8. **Days with nothing spent.** A count and a streak this month - the
   no-spend challenge, without a challenge.

**Later (2.2 or after)**
- Budgets per category, with a banner when one is close - only if wanted;
  exsy is a tracker first.
- Year in review: a "Wrapped" card at year end, made on the phone; shared
  only if the user chooses.
- Spending by weekday and time of day (late-night orders, weekend spends).

**Left out on purpose**
- Loans, credit, investment products - the complaint about axio.
- Investment and net-worth tracking - a different app.
- An AI chat - not needed to answer these questions, and it would mean
  sending data off the phone.

## Sources

- axio on Google Play: https://play.google.com/store/apps/details?id=com.daamitt.walnut.app
- Cashew on Google Play: https://play.google.com/store/apps/details?id=com.budget.tracker_app
- Money Manager on Google Play: https://play.google.com/store/apps/details?id=com.realbyteapps.moneymanagerfree
- Copilot vs Monarch: https://useorigin.com/resources/blog/copilot-vs-monarch-which-is-better-for-your-financial-life
- Monarch on recurring detection: https://www.monarchmoney.com/compare/ynab-alternative
- Fold's categorisation engine: https://setu.co/blog/a-deeper-look-inside-fold-s-categorisation-engine
- Cleo Money Rewind: https://www.meetcleo.com/blog/introducing-your-2022-money-rewind-report
- Loud budgeting (Bloomberg): https://www.bloomberg.com/news/articles/2024-01-23/-loud-budgeting-is-the-latest-gen-z-tiktok-trend-for-saving-money
- No-spend challenges on TikTok: https://www.ypulse.com/newsfeed/2024/01/12/young-people-on-tiktok-are-planning-no-spending-january-challenges/
- Expense app reviews (NerdWallet): https://www.nerdwallet.com/p/best/finance/expense-tracker-apps
- SMS expense trackers in India: https://getfinny.app/blog/sms-expense-tracking-app
