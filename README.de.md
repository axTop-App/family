![axTop Family](docs/images/header.png)

# axTop Family für Yuvomi

Termine, Aufgaben und Einkauf der ganzen Familie auf dem Handy, auch ohne Netz. axTop Family ist eine inoffizielle App für [Yuvomi](https://github.com/ulsklyc/yuvomi), den Open-Source-Familienplaner, den ihr selbst betreibt.

[English](README.md) · [Website](https://family.axtop.app) · [Datenschutzerklärung](https://family.axtop.app/datenschutz/)

## Die App bekommen

| | |
|---|---|
| **Android** | Bald bei Google Play |
| **iPhone und iPad** | Bald im App Store |

Ihr braucht einen eigenen Yuvomi-Server ab Version 2.95 oder einen Zugang zu einem. Ohne ihn funktioniert die App nicht.

<p>
  <img src="docs/images/today.png" width="24%" alt="Die Seite „Heute“ mit zwei Terminen, drei Aufgaben und dem Abschnitt „Familie“">
  <img src="docs/images/calendar.png" width="24%" alt="Der Kalender des Monats, jede Person in ihrer Farbe">
  <img src="docs/images/tasks.png" width="24%" alt="Die Aufgaben der Familie, geordnet nach „Heute“ und „Demnächst“">
  <img src="docs/images/shopping.png" width="24%" alt="Eine Einkaufsliste, benutzt ohne Netz">
</p>

Die Familie auf den Bildern ist erfunden.

## Was die App kann

- **Heute auf einen Blick.** Termine, fällige Aufgaben, Müllabfuhr und offene Einkäufe auf einer Seite. Der Abschnitt „Familie“ zeigt, wer heute was vorhat. Auch offene gemeinsame Ausgaben stehen dort.
- **Gemeinsamer Kalender.** Monat, Woche, Tag oder Liste, jede Person in ihrer Farbe. Die Woche auch mit einer Spalte je Person. Einzelne Termine und Serien, mit Feiertagen, Ferien und Jahrestagen, dazu Kommentare.
- **Aufgaben für alle.** „Steuer morgen 9 Uhr“ eintippen, und Tag und Uhrzeit sind ausgefüllt. Zuweisen, Fälligkeit, Wiederholung und Unteraufgaben. Routinen und Vorlagen. Aufgaben, die reihum gehen. Punkte und Belohnungen für Kinder.
- **Einkauf und Küche.** Gemeinsame Einkaufslisten, sortiert nach Kategorien. Essensplan, Rezepte, auch von einer Webseite, und Vorrat. Zutaten wandern vom Essensplan auf die Einkaufsliste.
- **Budget.** Ausgaben, Abos und Darlehen, geteilte Ausgaben und die CSV-Datei der Bank. Die Auswertung zeigt zu jeder Kategorie, wie viel vom Ziel schon ausgegeben ist.
- **Und der ganze Rest.** Notizen, Kontakte, Geburtstage, Dokumente, Müllabfuhr, Schichtplan, Inventar, Haushaltshilfe und Gesundheit. Die App zeigt die Bereiche, die euer Haushalt in Yuvomi nutzt.
- **Alle auf demselben Stand.** Trägt jemand etwas ein, steht es nach etwa zehn Sekunden auch auf den anderen Geräten, solange die App dort offen ist. Dafür braucht ihr Yuvomi ab Version 2.104.
- **Auch im Funkloch.** Einkaufslisten und Aufgaben lest und ändert ihr auch ohne Netz. Den Kalender und vieles andere könnt ihr lesen. Sobald wieder Verbindung da ist, gleicht die App ab.
- **Erinnerungen vom Handy.** Erinnerungen an Termine und Aufgaben kommen direkt vom Gerät, auch ohne Netz und bei geschlossener App.
- **Auf dem Startbildschirm.** Unter Android zeigt das Widget „Heute“ den Tag, und am App-Symbol öffnet ihr direkt eine neue Aufgabe, einen Termin oder den Einkauf.

axTop Family gibt es auf Deutsch und Englisch, für Handy und Tablet, in hellem und dunklem Design. Die App läuft ab Android 7 und ab iOS 15. Einige Funktionen brauchen einen aktuellen Yuvomi-Server.

## Eure Daten bleiben bei euch

- Die App spricht nur mit dem Yuvomi-Server, den ihr eintragt.
- Keine Werbung, kein Tracking, keine Analyse.
- Kein Konto bei axTop.
- Außerhalb des Heimnetzes verbindet sich die App nur über https.
- Auf Wunsch öffnet sich die App erst mit Fingerabdruck, Gesicht oder Gerätesperre.

## Inoffiziell

axTop Family gehört nicht zum Yuvomi-Projekt und ist nicht mit ihm verbunden. Die App nutzt nur die dokumentierte API des Servers unter `/api/v1`.

Wenn in der App etwas nicht stimmt, macht bitte hier ein Issue auf. Fragen zum Server gehören zu [Yuvomi](https://github.com/ulsklyc/yuvomi).

## Selbst bauen

Die App ist in Flutter geschrieben. Ihr braucht Flutter ab 3.50, für Android das Android-SDK und für iOS einen Mac mit Xcode.

```sh
flutter pub get
flutter run
```

Die üblichen Schritte stehen im Makefile, `make hilfe` zählt sie auf:

```sh
make check   # Format, Analyse und alle Tests
make apk     # Paket für Android
make ios     # Bau für iPhone und iPad ohne Signatur
```

Der erzeugte Code für Datenbank und Texte liegt im Repository. Nach einer Änderung an `lib/core/db/database.dart` oder `lib/l10n/*.arb` erneuert ihn `make gen`.

**Signatur.** Ein Paket für Android wird mit dem eigenen Schlüssel signiert: `android/key.properties.example` nach `android/key.properties` kopieren und ausfüllen. Ohne die Datei nimmt der Bau den Debug-Schlüssel. Für iOS `ios/Runner.xcworkspace` in Xcode öffnen und das eigene Team und eine eigene Bundle-ID wählen.

## Tests

`flutter test` lässt die Tests in `test/` gegen einen Nachbau des Servers laufen, der zum Repository gehört (`test/support/fake_server.dart`). Er prüft jede Anfrage gegen die Schemas aus dem OpenAPI-Dokument des echten Servers.

`test_real/` misst diesen Nachbau an einem echten Yuvomi in Docker. Dafür braucht es ein lokales Image des Servers und ein paar Hilfsmittel, die nicht in diesem Repository liegen.

## Lizenz

MIT, siehe [LICENSE](LICENSE). Teile stammen aus Yuvomi (MIT) und Lucide (ISC), siehe [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

Der Name axTop und das App-Symbol gehören nicht zu dieser Lizenz. Wer eine eigene Fassung veröffentlicht, gibt ihr bitte einen anderen Namen und ein anderes Symbol.

Kontakt: support@axtop.app

Google Play ist eine Marke von Google LLC. App Store ist eine Dienstleistungsmarke von Apple Inc.
