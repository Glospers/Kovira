<p align="center">
  <img src="assets/banner.png" alt="Kovira" width="100%" />
</p>

A personal ledger built for the way money actually moves: cash in pocket,
mobile wallets, bank accounts, and the IOUs in between.

Built with Flutter. Android-first. Offline by default. No accounts. No ads.
No tracking.

<p align="center">
  <a href="https://play.google.com/store/apps/details?id=com.glosper.kovira"><b>Get it on Google Play</b></a>
</p>

<p align="center">
  <img src="screenshots/demo.gif" alt="Adding an expense, moving between pages, arranging tags and switching theme in Kovira" width="280" />
</p>

---

## Why Kovira exists

Most finance apps assume you have one bank account that syncs automatically,
and that every unit of money you spend leaves a digital trail behind it.
That's not how money works for most of the world.

Kovira is built for the mixed economy - where some money is cash, some is in
a mobile wallet, some is a bank balance, and a surprising amount of it is an
IOU between you and someone you know. All of it real, none of it fitting
neatly into what existing apps expect.

## What makes it different

- **Multi-account from day one.** Cash, mobile wallets, and bank accounts
  are first-class peers. Transfers between them are a core flow, not an
  afterthought.

- **Dues, tracked honestly.** Log what you owe as a
  proper dashboard item. Clear it fully or partially when you pay. No
  pretending an entry is settled just so the app accepts it.

- **One-tap income buttons.** Salary, rent collected, freelance payment,
  family transfer - assign each to a button. Tap once, money's in. Optional
  monthly reminder so you don't forget the days they normally arrive.

- **Bills that know the difference.** Fixed bills record instantly. Variable
  bills ask the amount each time. You decide which account pays at the
  moment of payment, or have fixed bills paid automatically on a day and
  time you set. If the account is short, nothing is taken and Kovira asks.

- **Goals tied to real money.** Set a savings goal, contribute from any
  account, watch the balance drop and the goal fill up. Withdraw to any
  account when you spend it. Not a wishlist counter - actual money movement.

- **Monthly budgets with month-by-month overrides.** Set a default cap per
  category. Override a single month when something special happens, without
  losing your default.

- **One expense, several accounts.** See the balance while you type. If one
  account can't cover it, pay the rest from another.

- **Made to fit you.** Eleven themes, each with a light and a dark side. Add
  entries step by step or all on one page, pick the bottom bar you prefer,
  and hold and drag tags into the order you like.

- **Help when you ask for it.** Every page has a Learn button that walks you
  through it. Tap it whenever you want, or never.

- **Offline-first. No account required.** Your data lives in an
  encrypted database on your phone. No signup, no cloud dependency, no harvesting.

## Backup and restore

Backups are optional and go to one of two places:

- **File** - saves an encrypted file wherever you choose, under any name
  you like. Share it through any messenger or keep it wherever you trust.
- **Google Drive** - encrypted copy stored in your own Drive. Restore
  anywhere you sign in with the same Google account.

Encryption is AES-256-CBC with a key derived from a password you set
(PBKDF2-HMAC-SHA256, 100,000 iterations, per-backup random salt and IV). The
same password restores on any phone, after a reinstall, or after a factory
reset. Lose the password and the backup cannot be opened. Kovira cannot
recover it for you. This is not a feature, it's a property of strong
encryption.

## Privacy

- Your ledger lives on your phone. Nowhere else by default.
- Optional backups go to **your** Google Drive as encrypted files. Nothing
  is uploaded to any server run by me or anyone else.
- No analytics. No crash reporters that phone home. No ad SDKs. No
  third-party trackers of any kind.
- Network access is used for the Google Drive backup you opt into, and by
  the Google Play version to check for app updates. Nothing else.
- Notification access is used only for reminders you set up yourself.

Read the full [Privacy Policy](https://glospers.github.io/Kovira/privacy.html).

## Screenshots

<table>
  <tr>
    <td align="center"><img src="screenshots/expenses.png" alt="Expenses" width="200" /><br />Expenses</td>
    <td align="center"><img src="screenshots/add-expense.png" alt="Adding an expense" width="200" /><br />Adding an expense</td>
    <td align="center"><img src="screenshots/bills.png" alt="Bills" width="200" /><br />Bills</td>
    <td align="center"><img src="screenshots/budget.png" alt="Budget" width="200" /><br />Budget</td>
  </tr>
  <tr>
    <td align="center"><img src="screenshots/graph.png" alt="Graphs" width="200" /><br />Graphs</td>
    <td align="center"><img src="screenshots/goals.png" alt="Goals" width="200" /><br />Goals</td>
    <td align="center"><img src="screenshots/tags.png" alt="Tags" width="200" /><br />Tags</td>
    <td align="center"><img src="screenshots/themes.png" alt="Themes" width="200" /><br />Themes</td>
  </tr>
</table>

The same page in the light theme, and in Rosé Pine with the dedicated bottom bar:

<p>
  <img src="screenshots/light.png" alt="Expenses in the light theme" width="200" />
  <img src="screenshots/rose-pine.png" alt="Expenses in Rosé Pine" width="200" />
</p>

All names and amounts shown are made up.

## Install

**Google Play** - https://play.google.com/store/apps/details?id=com.glosper.kovira

**iOS** - not yet. Planned, no date.

## Permissions and what they do

Kovira asks for the minimum set of permissions, and uses them only as
described:

- **Internet** - Google Drive backup, when you use it, and the Google Play
  update check.
- **Notifications** - reminders you create yourself (recurring income and
  transfers) and notices about automatic bills you set up. Kovira asks for
  this only when you first need it.
- **Run at startup** - puts your reminders back after the phone restarts.

## Tech stack

- **Flutter** - single codebase, fast iteration
- **SQLite** via `sqflite_sqlcipher` - encrypted local-first storage, integer-cents money
  representation
- **Google Drive API** - user-owned encrypted backups
- **Material 3** - eleven built-in light and dark themes, including Rosé Pine,
  Catppuccin, Nord and more
- No third-party analytics, crash reporters, or ad SDKs

Bugs and feature requests go in [Issues](https://github.com/Glospers/Kovira/issues).

## License

Kovira is **proprietary, all rights reserved**. The source is published
in this repository for transparency and review only. See [LICENSE](LICENSE)
for the full text. You may not copy, modify, redistribute, or build derivative
works without prior written permission from the copyright holder. Contact via
the repository for licensing or commercial inquiries.

---

Built by [Glosper Studio](https://glosperstudio.com/).
