![axTop Family](docs/images/header.png)

# axTop Family for Yuvomi

Your family's calendar, tasks and shopping on your phone, even offline. axTop Family is an unofficial app for [Yuvomi](https://github.com/ulsklyc/yuvomi), the open-source family planner you host yourself.

[Deutsch](README.de.md) · [Website](https://family.axtop.app) · [Privacy policy](https://family.axtop.app/datenschutz/)

## Get the app

| | |
|---|---|
| **Android** | Coming soon to Google Play |
| **iPhone and iPad** | Coming soon to the App Store |

You need your own Yuvomi server, version 2.95 or later, or access to one. Without it the app does not work.

<p>
  <img src="docs/images/today.png" width="24%" alt="The page “Today” with two appointments, three tasks and the section “Family”">
  <img src="docs/images/calendar.png" width="24%" alt="The calendar of the month, every person in their own colour">
  <img src="docs/images/tasks.png" width="24%" alt="The family's tasks, sorted into “Today” and “Coming up”">
  <img src="docs/images/shopping.png" width="24%" alt="A shopping list, used without a connection">
</p>

The pictures show the German version. The family in them is made up.

## What it does

- **Today at a glance.** Appointments, tasks that are due, waste collection and open shopping on one page. The section “Family” shows what everyone is up to today. Open shared expenses are there too.
- **Shared calendar.** Month, week, day or list, with a colour for each person. See the week with a column for each person too. Single appointments and series, with public holidays, school holidays and anniversaries, plus comments.
- **Tasks for everyone.** Type “Pay taxes tomorrow at 9”, and day and time are filled in. Assign people, set due dates, repeat tasks and add subtasks. Routines and templates. Tasks that take turns. Points and rewards for children.
- **Shopping and kitchen.** Shared shopping lists, sorted by category. Meal plan, recipes, from a website too, and pantry. Ingredients go from the meal plan to the shopping list.
- **Budget.** Expenses, subscriptions and loans, shared expenses and your bank’s CSV file. The report shows how much of each category’s target has been spent.
- **Everything else.** Notes, contacts, birthdays, documents, waste collection, shift schedule, inventory, housekeeping and health. The app shows the areas your household uses in Yuvomi.
- **Everyone up to date.** When someone adds something, it shows up on the other devices after about ten seconds while the app is open there. This needs Yuvomi 2.104 or later.
- **Works without a connection.** Read and change shopping lists and tasks offline. The calendar and much more can be read. Once you are back online, the app syncs.
- **Reminders from your phone.** Reminders for appointments and tasks come straight from the device, even offline and with the app closed.
- **On your home screen.** On Android the widget “Today” shows the day, and the app icon opens a new task, appointment or the shopping list directly.

axTop Family is available in English and German, for phones and tablets, with a light and a dark design. It runs on Android 7 or later and on iOS 15 or later. Some features need a recent Yuvomi server.

## Your data stays with you

- The app only talks to the Yuvomi server you enter.
- No ads, no tracking, no analytics.
- No axTop account.
- Outside your home network the app only connects over https.
- If you like, the app opens only with fingerprint, face or screen lock.

## Unofficial

axTop Family is not part of the Yuvomi project and not affiliated with it. It only uses the documented API of the server under `/api/v1`.

If something is wrong in the app, please open an issue here. Questions about the server belong to [Yuvomi](https://github.com/ulsklyc/yuvomi).

## Build it yourself

The app is written in Flutter. You need Flutter 3.50 or later, the Android SDK for Android, and a Mac with Xcode for iOS.

```sh
flutter pub get
flutter run
```

The Makefile has the usual steps. `make hilfe` lists them (in German):

```sh
make check   # format, analysis and all tests
make apk     # release package for Android
make ios     # build for iPhone and iPad without signing
```

Generated code for the database and the texts is checked in. After a change to `lib/core/db/database.dart` or `lib/l10n/*.arb`, run `make gen`.

**Signing.** A release for Android is signed with your own key: copy `android/key.properties.example` to `android/key.properties` and fill it in. Without that file the build uses the debug key. For iOS, open `ios/Runner.xcworkspace` in Xcode and choose your own team and bundle identifier.

## Tests

`flutter test` runs the tests in `test/` against a stand-in for the server that is part of this repository (`test/support/fake_server.dart`). It checks every request against the schemas from the server's own OpenAPI document.

`test_real/` measures that stand-in against a real Yuvomi in Docker. It needs a local image of the server and a few helpers that are not in this repository.

## Licence

MIT, see [LICENSE](LICENSE). Parts come from Yuvomi (MIT) and Lucide (ISC), see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

The name axTop and the app icon are not part of that licence. If you publish a version of your own, please give it another name and another icon.

Contact: support@axtop.app

Google Play is a trademark of Google LLC. App Store is a service mark of Apple Inc.
