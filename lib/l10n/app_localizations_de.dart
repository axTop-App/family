// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for German (`de`).
class AppLocalizationsDe extends AppLocalizations {
  AppLocalizationsDe([String locale = 'de']) : super(locale);

  @override
  String get appTitle => 'axTop Family';

  @override
  String get cancel => 'Abbrechen';

  @override
  String get save => 'Speichern';

  @override
  String get delete => 'Löschen';

  @override
  String get rename => 'Umbenennen';

  @override
  String get add => 'Hinzufügen';

  @override
  String get undo => 'Rückgängig';

  @override
  String get continueLabel => 'Weiter';

  @override
  String get back => 'Zurück';

  @override
  String get more => 'Mehr';

  @override
  String get welcomeTitle => 'Mit deinem Yuvomi verbinden';

  @override
  String get welcomeIntro =>
      'Gib die Adresse ein, unter der du Yuvomi im Browser öffnest.';

  @override
  String get serverAddressLabel => 'Server-Adresse';

  @override
  String get serverInsecureWarning =>
      'Diese Adresse ist nicht verschlüsselt (http). Passwort und Daten lassen sich im Netzwerk mitlesen.';

  @override
  String get connect => 'Verbinden';

  @override
  String get errorAddressInvalid => 'Das ist keine gültige Adresse.';

  @override
  String get errorNotYuvomi =>
      'Unter dieser Adresse antwortet kein Yuvomi-Server.';

  @override
  String get errorServerTooOld =>
      'Dieser Server ist zu alt für die App. Aktualisiere Yuvomi auf Version 2.84 oder neuer.';

  @override
  String get errorSetupRequired =>
      'Dieser Server ist noch nicht eingerichtet. Schließe die Einrichtung zuerst im Browser ab.';

  @override
  String get errorNetwork =>
      'Der Server ist nicht erreichbar. Prüfe die Adresse und deine Verbindung.';

  @override
  String get errorRateLimited => 'Zu viele Versuche. Warte einen Moment.';

  @override
  String get errorServer =>
      'Der Server meldet einen Fehler. Versuch es später noch einmal.';

  @override
  String get errorGeneric => 'Das hat nicht geklappt.';

  @override
  String signInAt(String server) {
    return 'Anmelden bei $server';
  }

  @override
  String get methodPassword => 'Passwort';

  @override
  String get methodPairingCode => 'Kopplungscode';

  @override
  String get usernameLabel => 'Benutzername';

  @override
  String get passwordLabel => 'Passwort';

  @override
  String get deviceNameLabel => 'Name dieses Geräts';

  @override
  String get deviceNameHelp =>
      'So erscheint das Gerät in Yuvomi unter „Angemeldete Geräte“.';

  @override
  String get signIn => 'Anmelden';

  @override
  String get pairingCodeLabel => 'Kopplungscode';

  @override
  String get pairingHelp =>
      'Den Code erzeugst du in der Web-App unter Einstellungen → Konto → Angemeldete Geräte → Gerät koppeln. Er gilt fünf Minuten und nur einmal.';

  @override
  String get pair => 'Koppeln';

  @override
  String get ssoHint =>
      'Dieser Server nutzt Single Sign-on. Melde dich im Browser an und erzeuge dort einen Kopplungscode.';

  @override
  String get errorCredentials => 'Benutzername oder Passwort stimmt nicht.';

  @override
  String get errorAccountCannotSignIn =>
      'Dieses Konto kann sich nicht anmelden.';

  @override
  String get errorPasswordLoginDisabled =>
      'Auf diesem Server ist die Anmeldung mit Passwort abgeschaltet. Nutze einen Kopplungscode.';

  @override
  String get errorPairingCode =>
      'Der Code ist unbekannt, abgelaufen oder schon benutzt.';

  @override
  String get errorNotHouseholdMember =>
      'Mit diesem Konto lässt sich kein Gerät anmelden.';

  @override
  String get secondFactorTitle => 'Zweiter Faktor';

  @override
  String get secondFactorHelp =>
      'Gib den sechsstelligen Code aus deiner Authenticator-App ein oder einen Wiederherstellungscode.';

  @override
  String get secondFactorLabel => 'Code';

  @override
  String get errorSecondFactor => 'Der Code stimmt nicht.';

  @override
  String get errorSecondFactorExpired =>
      'Die Anmeldung ist abgelaufen. Beginne noch einmal.';

  @override
  String get changeServer => 'Anderer Server';

  @override
  String get sessionEndedNotice =>
      'Du wurdest abgemeldet. Melde dich wieder an – noch nicht übertragene Änderungen bleiben erhalten.';

  @override
  String get pairLinkTitle => 'Gerät koppeln?';

  @override
  String pairLinkBody(String server) {
    return 'Diese App wird mit $server verbunden.';
  }

  @override
  String get pairLinkSignedIn =>
      'Du bist bereits angemeldet. Melde dich ab, um ein anderes Konto zu koppeln.';

  @override
  String get navShopping => 'Einkauf';

  @override
  String get navTasks => 'Aufgaben';

  @override
  String get syncStatusSynced => 'Auf dem aktuellen Stand';

  @override
  String get syncStatusSyncing => 'Wird abgeglichen …';

  @override
  String get syncStatusOffline =>
      'Offline – Änderungen werden später übertragen';

  @override
  String get syncStatusError => 'Abgleich fehlgeschlagen';

  @override
  String get syncTitle => 'Abgleich';

  @override
  String pendingChanges(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Änderungen warten',
      one: '1 Änderung wartet',
      zero: 'Keine Änderung wartet',
    );
    return '$_temp0';
  }

  @override
  String lastSync(String time) {
    return 'Zuletzt abgeglichen: $time';
  }

  @override
  String get neverSynced => 'Noch nicht abgeglichen';

  @override
  String get syncNow => 'Jetzt abgleichen';

  @override
  String get issuesTitle => 'Nicht übernommene Änderungen';

  @override
  String get issuesHint =>
      'Der Server hat diese Änderungen abgelehnt. Auf dem Gerät wurden sie zurückgenommen.';

  @override
  String get issuesClear => 'Liste leeren';

  @override
  String issueLine(String subject, String op) {
    String _temp0 = intl.Intl.selectLogic(op, {
      'create': 'Anlegen',
      'update': 'Ändern',
      'status': 'Statuswechsel',
      'check': 'Abhaken in der Beschreibung',
      'delete': 'Löschen',
      'clear_checked': 'Entfernen der abgehakten Artikel',
      'dismiss': 'Verwerfen der Erinnerung',
      'set': 'Setzen der Erinnerung',
      'clear': 'Entfernen der Erinnerung',
      'other': 'Änderung',
    });
    return '„$subject“: $_temp0 abgelehnt';
  }

  @override
  String refusedSnack(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Änderungen wurden vom Server abgelehnt.',
      one: 'Eine Änderung wurde vom Server abgelehnt.',
    );
    return '$_temp0';
  }

  @override
  String get readOnlyNotice => 'Du hast hier nur Leserechte.';

  @override
  String get noAccessTitle => 'Kein Zugriff';

  @override
  String get noAccessBody => 'Dein Konto darf diesen Bereich nicht öffnen.';

  @override
  String get noLists => 'Keine Listen';

  @override
  String get noListsDescription =>
      'Eine Liste pro Einkauf oder Laden, für den ganzen Haushalt sichtbar.';

  @override
  String get newList => 'Neue Liste';

  @override
  String get listNameLabel => 'Name der Liste';

  @override
  String get renameList => 'Liste umbenennen';

  @override
  String get deleteList => 'Liste löschen';

  @override
  String deleteListConfirm(String name) {
    return 'Liste „$name“ löschen?';
  }

  @override
  String get deleteListConfirmDetail => 'Die Artikel gehen mit der Liste.';

  @override
  String listSummary(int open, int checked) {
    return '$open offen · $checked abgehakt';
  }

  @override
  String get listEmptySummary => 'Leer';

  @override
  String get emptyList => 'Die Liste ist leer';

  @override
  String get emptyListDescription =>
      'Der Name genügt – Menge und Kategorie sind optional.';

  @override
  String get addItemHint => 'Artikel hinzufügen';

  @override
  String checkedSection(int count) {
    return 'Abgehakt ($count)';
  }

  @override
  String get clearChecked => 'Abgehakte entfernen';

  @override
  String itemsRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Artikel entfernt.',
      one: '1 Artikel entfernt.',
    );
    return '$_temp0';
  }

  @override
  String itemDeleted(String name) {
    return '„$name“ gelöscht.';
  }

  @override
  String get editItem => 'Artikel bearbeiten';

  @override
  String get itemNameLabel => 'Name';

  @override
  String get itemQuantityLabel => 'Menge';

  @override
  String get itemCategoryLabel => 'Kategorie';

  @override
  String get itemNotesLabel => 'Notiz';

  @override
  String get itemUrlLabel => 'Link';

  @override
  String get openLink => 'Link öffnen';

  @override
  String get listGone => 'Diese Liste gibt es nicht mehr.';

  @override
  String get listReadOnly => 'Diese Liste nimmt keine neuen Artikel an.';

  @override
  String get filterMine => 'Meine';

  @override
  String get filterAll => 'Alle';

  @override
  String get sectionOverdue => 'Überfällig';

  @override
  String get sectionToday => 'Heute';

  @override
  String get sectionUpcoming => 'Demnächst';

  @override
  String get sectionLater => 'Später';

  @override
  String get sectionNoDate => 'Ohne Datum';

  @override
  String sectionDone(int count) {
    return 'Erledigt ($count)';
  }

  @override
  String get noTasks => 'Keine Aufgaben';

  @override
  String get noTasksDescription =>
      'Alles erledigt – oder noch nichts angelegt.';

  @override
  String get newTask => 'Neue Aufgabe';

  @override
  String get taskTitleLabel => 'Titel';

  @override
  String get taskDescriptionLabel => 'Beschreibung';

  @override
  String get taskDescriptionHint => 'Markdown wird unterstützt.';

  @override
  String get taskDescriptionEdit => 'Beschreibung bearbeiten';

  @override
  String get taskDueDateLabel => 'Fällig am';

  @override
  String get taskDueTimeLabel => 'Uhrzeit';

  @override
  String get taskNoDate => 'Kein Datum';

  @override
  String get taskNoTime => 'Keine Uhrzeit';

  @override
  String get removeDate => 'Datum entfernen';

  @override
  String get removeTime => 'Uhrzeit entfernen';

  @override
  String get taskPriorityLabel => 'Priorität';

  @override
  String get taskCategoryLabel => 'Kategorie';

  @override
  String get taskAssigneesLabel => 'Zugewiesen an';

  @override
  String get subtasksLabel => 'Unteraufgaben';

  @override
  String get addSubtaskHint => 'Unteraufgabe hinzufügen';

  @override
  String get deleteTask => 'Aufgabe löschen';

  @override
  String deleteTaskConfirm(String title) {
    return '„$title“ löschen?';
  }

  @override
  String get deleteTaskConfirmDetail => 'Unteraufgaben werden mit gelöscht.';

  @override
  String get taskDeleted => 'Aufgabe gelöscht.';

  @override
  String get taskGone => 'Diese Aufgabe gibt es nicht mehr.';

  @override
  String get taskLockedNotice =>
      'Diese Aufgabe ist gesperrt. Du kannst sie abhaken und kommentieren.';

  @override
  String get taskRecurring => 'Wiederholt sich';

  @override
  String get taskReminderLabel => 'Erinnerung';

  @override
  String get taskReminderNone => 'Keine';

  @override
  String taskReminderLead(String lead) {
    String _temp0 = intl.Intl.selectLogic(lead, {
      'atDue': 'Zur Fälligkeit',
      'min15': '15 Minuten vorher',
      'hour1': '1 Stunde vorher',
      'day1': '1 Tag vorher',
      'day2': '2 Tage vorher',
      'week1': '1 Woche vorher',
      'week2': '2 Wochen vorher',
      'other': 'Vorher',
    });
    return '$_temp0';
  }

  @override
  String get taskReminderOwnMoment => 'Eigener Zeitpunkt';

  @override
  String get taskReminderOwnMomentChoose => 'Eigener Zeitpunkt …';

  @override
  String taskReminderWithMoment(String choice, String moment) {
    return '$choice · $moment';
  }

  @override
  String get taskReminderLoading => 'Wird geladen …';

  @override
  String get taskReminderUnknown => 'Ohne Netz nicht bekannt';

  @override
  String get taskReminderNeedsDueDate =>
      'Eine Erinnerung braucht ein Fälligkeitsdatum.';

  @override
  String get taskReminderPast => 'Der Zeitpunkt muss in der Zukunft liegen.';

  @override
  String get taskReminderHintWaiting =>
      'Dieses Gerät erinnert erst, wenn die Änderung übertragen ist.';

  @override
  String get taskReminderHintDeviceSilent =>
      'Erinnerungen sind auf diesem Gerät ausgeschaltet oder blockiert. Benachrichtigt wirst du hier nicht.';

  @override
  String get removeReminder => 'Erinnerung entfernen';

  @override
  String get taskMarkDone => 'Als erledigt markieren';

  @override
  String get taskReopen => 'Wieder öffnen';

  @override
  String get titleRequired => 'Gib einen Titel ein.';

  @override
  String get priorityNone => 'Keine';

  @override
  String get priorityLow => 'Niedrig';

  @override
  String get priorityMedium => 'Mittel';

  @override
  String get priorityHigh => 'Hoch';

  @override
  String get priorityUrgent => 'Dringend';

  @override
  String get statusInProgress => 'In Bearbeitung';

  @override
  String get categoryHousehold => 'Haushalt';

  @override
  String get categorySchool => 'Schule';

  @override
  String get categoryShopping => 'Einkauf';

  @override
  String get categoryRepair => 'Reparatur';

  @override
  String get categoryHealth => 'Gesundheit';

  @override
  String get categoryFinance => 'Finanzen';

  @override
  String get categoryLeisure => 'Freizeit';

  @override
  String get categoryMisc => 'Sonstiges';

  @override
  String get today => 'Heute';

  @override
  String get tomorrow => 'Morgen';

  @override
  String get yesterday => 'Gestern';

  @override
  String subtaskProgress(int done, int total) {
    return '$done/$total';
  }

  @override
  String get accountTitle => 'Konto';

  @override
  String get signOut => 'Abmelden';

  @override
  String get signOutConfirmTitle => 'Abmelden?';

  @override
  String get signOutConfirmBody =>
      'Die Daten auf diesem Gerät werden entfernt. Auf dem Server bleibt alles erhalten.';

  @override
  String signOutPendingWarning(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count Änderungen wurden noch nicht übertragen und gehen verloren.',
      one: '1 Änderung wurde noch nicht übertragen und geht verloren.',
    );
    return '$_temp0';
  }

  @override
  String get openInBrowserTitle => 'Im Browser öffnen';

  @override
  String get openInBrowserHint =>
      'Nur in der Web-App: ihre Übersicht und die Verwaltung des Servers.';

  @override
  String get moduleDashboard => 'Übersicht';

  @override
  String get moduleCalendar => 'Kalender';

  @override
  String get moduleMeals => 'Mahlzeiten';

  @override
  String get moduleRecipes => 'Rezepte';

  @override
  String get modulePantry => 'Vorrat';

  @override
  String get moduleNotes => 'Notizen';

  @override
  String get moduleDocuments => 'Dokumente';

  @override
  String get moduleInventory => 'Inventar';

  @override
  String get moduleBudget => 'Budget';

  @override
  String get moduleContacts => 'Kontakte';

  @override
  String get moduleBirthdays => 'Geburtstage';

  @override
  String get moduleHousekeeping => 'Haushaltshilfe';

  @override
  String get moduleWaste => 'Entsorgung';

  @override
  String get moduleRewards => 'Belohnungen';

  @override
  String get moduleHealth => 'Gesundheit';

  @override
  String get moduleSchedule => 'Schichtplan';

  @override
  String get moduleSettings => 'Einstellungen';

  @override
  String get aboutTitle => 'Über die App';

  @override
  String get aboutUnofficial =>
      'Inoffizielle App für Yuvomi. Sie gehört nicht zum Yuvomi-Projekt und spricht nur mit deinem eigenen Server.';

  @override
  String get licenses => 'Lizenzen';

  @override
  String get statusOpen => 'Offen';

  @override
  String get statusDone => 'Erledigt';

  @override
  String get reminderGeneric => 'Erinnerung';

  @override
  String get reminderLabelSubscriptions => 'Abonnements';

  @override
  String get reminderLabelCycle => 'Zyklus';

  @override
  String get reminderLabelPrevention => 'Vorsorge';

  @override
  String get reminderLabelFasting => 'Fasten';

  @override
  String get reminderCycleLogNudge => 'Täglich an das Eintragen erinnern';

  @override
  String reminderCycleNextPeriod(String date) {
    return 'Nächste Periode – $date';
  }

  @override
  String reminderCyclePartner(String name, String date) {
    return 'Periode von $name: voraussichtlicher Beginn am $date.';
  }

  @override
  String reminderCyclePartnerNeutral(String date) {
    return 'Partner-Erinnerung: Periode – $date';
  }

  @override
  String get reminderFastingGoal => 'Ziel erreicht';

  @override
  String get reminderFastingNext => 'Zeit für dein nächstes Fasten';

  @override
  String reminderPreventionFor(String title, String name) {
    return '$title – $name';
  }

  @override
  String reminderMoveWaited(String item, String target, String back) {
    return '„$item“ wurde nicht nach „$target“ verschoben: Der Abgleich von „$back“ ist seit über einer Woche aus. Der Artikel erscheint wieder auf „$back“, sobald die Liste eingeschaltet wird.';
  }

  @override
  String reminderMoveRefused(String item, String back, String target) {
    return '„$item“ steht wieder auf „$back“: Der Server hat den Artikel in „$target“ nicht angenommen.';
  }

  @override
  String get reminderActionDone => 'Erledigt';

  @override
  String get reminderActionLater => 'Später';

  @override
  String get reminderChannelHousehold => 'Haushalt';

  @override
  String get reminderChannelTasksDescription => 'Erinnerungen an Aufgaben';

  @override
  String get reminderChannelCalendarDescription =>
      'Erinnerungen an Termine und Geburtstage';

  @override
  String get reminderChannelHouseholdDescription =>
      'Entsorgung, Inventar, Vorrat, Dokumente, Abos, Schichtplan und Meldungen der Einkaufsliste';

  @override
  String get reminderChannelHealthDescription =>
      'Zyklus, Vorsorge und Fasten. Diese Erinnerungen erscheinen nicht auf dem Sperrbildschirm, erst nach dem Entsperren.';

  @override
  String get remindersTitle => 'Erinnerungen';

  @override
  String get remindersSwitch => 'Erinnerungen an diesem Gerät';

  @override
  String get remindersSwitchDetail =>
      'Was in Yuvomi fällig wird, erscheint als Benachrichtigung, auch ohne Netz und bei geschlossener App. Wann erinnert wird, stellst du dort ein, wo es steht, etwa an der Aufgabe oder am Termin.';

  @override
  String get remindersStateActive => 'Aktiv';

  @override
  String get remindersStateOff => 'Auf diesem Gerät ausgeschaltet';

  @override
  String get remindersStateBlocked =>
      'Benachrichtigungen sind für die App blockiert. Erlaube sie in den Systemeinstellungen.';

  @override
  String get remindersStateInexact =>
      'Aktiv, aber das System erlaubt der App keine exakten Zeitpunkte. Erinnerungen können verspätet kommen.';

  @override
  String get remindersStateNoAccess =>
      'Deinem Konto fehlt auf dem Server der Zugriff auf die Erinnerungen.';

  @override
  String get remindersOpenSettings => 'Systemeinstellungen öffnen';

  @override
  String get remindersHintDuplicates =>
      'Hast du in Yuvomi zusätzlich Web-Push, ntfy, Gotify oder E-Mail eingerichtet, kommt eine Erinnerung doppelt.';

  @override
  String get remindersHintBattery =>
      'Manche Geräte verzögern Benachrichtigungen, um Akku zu sparen. Nimm die App dann in den Akku-Einstellungen von der Optimierung aus.';

  @override
  String get reminderPermissionTitle => 'Erinnerungen als Benachrichtigung';

  @override
  String get reminderPermissionBody =>
      'Die App kann dich an Aufgaben, Termine und anderes aus Yuvomi erinnern: pünktlich, auch ohne Netz und bei geschlossener App. Dafür braucht sie die Erlaubnis, Benachrichtigungen zu zeigen.';

  @override
  String get reminderPermissionSkip => 'Nicht jetzt';

  @override
  String get eventAllDay => 'Ganztägig';

  @override
  String eventTimeRange(String from, String to) {
    return '$from – $to';
  }

  @override
  String eventTimeFrom(String time) {
    return 'ab $time';
  }

  @override
  String eventTimeUntil(String time) {
    return 'bis $time';
  }

  @override
  String eventBirthdayTurns(String name, int age) {
    return '$name wird $age';
  }

  @override
  String eventBirthdayOf(String name) {
    return 'Geburtstag von $name';
  }

  @override
  String eventNameDayOf(String name) {
    return 'Namenstag von $name';
  }

  @override
  String get retry => 'Erneut versuchen';

  @override
  String get calendarViewMonth => 'Monat';

  @override
  String get calendarViewList => 'Liste';

  @override
  String get calendarDayEmpty => 'An diesem Tag steht nichts an.';

  @override
  String calendarDayEvents(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Termine',
      one: '1 Termin',
      zero: 'keine Termine',
    );
    return '$_temp0';
  }

  @override
  String get calendarListEmpty => 'Keine kommenden Termine';

  @override
  String get calendarListEmptyDescription =>
      'Hier erscheinen die Termine des Haushalts, sobald es welche gibt.';

  @override
  String calendarListEnd(String date) {
    return 'Die Liste reicht bis $date. Spätere Termine zeigt die Monatsansicht.';
  }

  @override
  String get calendarMonthOffline =>
      'Dieser Monat kann ohne Netz nicht geladen werden.';

  @override
  String get calendarMonthFailed => 'Dieser Monat konnte nicht geladen werden.';

  @override
  String get eventScreenTitle => 'Termin';

  @override
  String get eventCancelled => 'Abgesagt';

  @override
  String get eventRepeats => 'Wiederholt sich';

  @override
  String get eventPrivate => 'Privat: Nur du siehst diesen Termin.';

  @override
  String get eventAssigneesOnly =>
      'Nur die zugewiesenen Personen sehen diesen Termin.';

  @override
  String get eventAttachment => 'Anhang';

  @override
  String get eventAttachmentHint => 'Öffnen lässt er sich in der Web-App.';

  @override
  String get eventLocationOpen => 'In einer Karten-App öffnen';

  @override
  String get eventNoMapsApp => 'Keine Karten-App gefunden.';

  @override
  String get eventGoneTitle => 'Diesen Termin gibt es nicht mehr';

  @override
  String get eventGoneBody => 'Er wurde gelöscht oder verlegt.';

  @override
  String get todayEvents => 'Termine';

  @override
  String get todayNotes => 'Außerdem heute';

  @override
  String get todayEmptyTitle => 'Heute steht nichts an';

  @override
  String get todayEmptyBody => 'Keine Termine und keine fälligen Aufgaben.';

  @override
  String get todayEmptyMine => 'Dir ist heute nichts zugewiesen.';

  @override
  String get todayPickupToday => 'Abholung heute';

  @override
  String get todayPickupTomorrow => 'Abholung morgen. Heute rausstellen.';

  @override
  String get todayShift => 'Deine Schicht heute';

  @override
  String todayShiftUntilTomorrow(String start, String end) {
    return '$start – morgen $end';
  }

  @override
  String todayShoppingOpen(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Artikel offen',
      one: '1 Artikel offen',
    );
    return '$_temp0';
  }

  @override
  String todayShoppingLists(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'auf $count Einkaufslisten',
      one: 'auf einer Einkaufsliste',
    );
    return '$_temp0';
  }

  @override
  String get eventNew => 'Neuer Termin';

  @override
  String get eventEdit => 'Termin bearbeiten';

  @override
  String get eventEditAction => 'Bearbeiten';

  @override
  String get eventTitleLabel => 'Titel';

  @override
  String get eventStartLabel => 'Beginn';

  @override
  String get eventEndLabel => 'Ende';

  @override
  String get eventFirstDayLabel => 'Erster Tag';

  @override
  String get eventLastDayLabel => 'Letzter Tag';

  @override
  String get eventNoEnd => 'Ohne Ende';

  @override
  String get eventSameDay => 'Nur dieser Tag';

  @override
  String get eventRemoveEnd => 'Ende entfernen';

  @override
  String get eventEndBeforeStart => 'Das Ende liegt vor dem Beginn.';

  @override
  String get eventTimesOfDevice =>
      'Die Uhrzeiten sind die dieses Geräts. Im Haushalt gilt eine andere Zeitzone.';

  @override
  String get eventRepeatLabel => 'Wiederholung';

  @override
  String get eventRepeatEndsBeforeStart => 'Die Serie endet vor ihrem Beginn.';

  @override
  String get eventDayFixed =>
      'Den Tag dieser Serie änderst du in der Web-App. Die Uhrzeit lässt sich hier ändern.';

  @override
  String get eventLocationLabel => 'Ort';

  @override
  String get eventDescriptionLabel => 'Beschreibung';

  @override
  String get eventAssigneesLabel => 'Zugewiesen an';

  @override
  String eventPersonGone(String name) {
    return '$name gehört nicht mehr zum Haushalt und wurde aus der Auswahl genommen.';
  }

  @override
  String eventPersonUnknown(int id) {
    return 'Person $id';
  }

  @override
  String get eventVisibilityLabel => 'Sichtbar für';

  @override
  String eventVisibility(String visibility) {
    String _temp0 = intl.Intl.selectLogic(visibility, {
      'all': 'Alle',
      'assignees': 'Nur die Zugewiesenen',
      'private': 'Nur ich',
      'other': 'Alle',
    });
    return '$_temp0';
  }

  @override
  String get eventCalendarLabel => 'Kalender';

  @override
  String get eventRemindersLabel => 'Erinnerungen';

  @override
  String get eventReminderAdd => 'Erinnerung hinzufügen';

  @override
  String eventReminderLead(String lead) {
    String _temp0 = intl.Intl.selectLogic(lead, {
      'atDue': 'Zum Beginn',
      'min15': '15 Minuten vorher',
      'hour1': '1 Stunde vorher',
      'day1': '1 Tag vorher',
      'day2': '2 Tage vorher',
      'week1': '1 Woche vorher',
      'week2': '2 Wochen vorher',
      'other': 'Vorher',
    });
    return '$_temp0';
  }

  @override
  String get eventRemindersUnreadable =>
      'Die Erinnerungen können gerade nicht geladen werden. Mit Netz lassen sie sich ändern.';

  @override
  String get eventRemindersFull =>
      'Mehr als fünf Erinnerungen je Termin gehen nicht.';

  @override
  String get eventRemindersSeriesHint =>
      'Eine Serie erinnert nur vor ihrem ersten Termin. An einem einzelnen Termin der Serie lässt sich eine eigene Erinnerung setzen.';

  @override
  String get eventRemindersInheritedHint =>
      'Die Erinnerung der Serie gilt ihrem ersten Termin. Was du hier setzt, gilt nur diesem Termin.';

  @override
  String get eventReminderSameAsSeries =>
      'Der Server erinnert an einen einzelnen Termin nicht, wenn er dieselben Erinnerungen hat wie die Serie. Wähle einen anderen Vorlauf.';

  @override
  String get eventReminderAfterStart =>
      'An einem einzelnen Termin einer Serie kann nur bis zum Beginn erinnert werden.';

  @override
  String eventWriteFailure(String failure) {
    String _temp0 = intl.Intl.selectLogic(failure, {
      'offline': 'Keine Verbindung zum Server. Ohne Netz kann nicht gespeichert werden; deine Eingaben bleiben stehen.',
      'unanswered': 'Es ist unklar, ob gespeichert wurde: Die Antwort des Servers blieb aus. Sieh im Kalender nach, bevor du es noch einmal versuchst.',
      'temporary': 'Der Server konnte gerade nicht speichern. Versuch es gleich noch einmal.',
      'rateLimited':
          'Zu viele Anfragen in kurzer Zeit. Versuch es in Kürze noch einmal.',
      'readOnly': 'Der Kalender ist für dieses Konto nur lesbar.',
      'notOwner': 'Du kannst nur Termine ändern, die du angelegt hast oder denen du zugewiesen bist.',
      'noAccess': 'Dieses Konto hat keinen Zugriff auf den Kalender mehr.',
      'forbidden': 'Der Server erlaubt das diesem Konto nicht.',
      'gone': 'Diesen Termin gibt es nicht mehr.',
      'stale': 'Die Serie wurde inzwischen geändert. Der Kalender zeigt ihren neuen Stand.',
      'endBeforeStart': 'Das Ende liegt vor dem Beginn.',
      'repeatEmpty': 'Diese Wiederholung ergibt keinen Termin.',
      'calendarGone': 'Diesen Kalender gibt es nicht mehr.',
      'attachmentUploadRefused':
          'Einen Anhang hinzufügen darf nur, wer Dokumente bearbeiten darf.',
      'attachmentChangeRefused': 'Diesen Anhang kannst du nicht ändern: Das Dokument ist privat, oder dir fehlt das Recht auf Dokumente.',
      'attachmentTooLarge': 'Der Anhang ist zu groß.',
      'attachmentUnreadable': 'Der Anhang konnte nicht gelesen werden.',
      'seriesChanged': 'Die Serie wurde gerade an anderer Stelle geändert. Bitte erneut speichern.',
      'storageChanged': 'Der Speicherort der Dokumente wurde gerade geändert. Bitte erneut speichern.',
      'other': 'Der Server hat die Eingaben nicht angenommen.',
    });
    return '$_temp0';
  }

  @override
  String eventDeleteFailure(String failure) {
    String _temp0 = intl.Intl.selectLogic(failure, {
      'offline':
          'Keine Verbindung zum Server. Ohne Netz kann nicht gelöscht werden.',
      'unanswered': 'Es ist unklar, ob gelöscht wurde: Die Antwort des Servers blieb aus. Der Kalender zeigt es, sobald er neu gelesen ist.',
      'temporary': 'Der Server konnte gerade nicht löschen. Versuch es gleich noch einmal.',
      'rateLimited':
          'Zu viele Anfragen in kurzer Zeit. Versuch es in Kürze noch einmal.',
      'readOnly': 'Der Kalender ist für dieses Konto nur lesbar.',
      'notOwner': 'Du kannst nur Termine löschen, die du angelegt hast oder denen du zugewiesen bist.',
      'noAccess': 'Dieses Konto hat keinen Zugriff auf den Kalender mehr.',
      'stale': 'Die Serie wurde inzwischen geändert. Der Kalender zeigt ihren neuen Stand.',
      'foreignOccurrence': 'Dieser geänderte Termin gehört zu einer Serie in einem synchronisierten Kalender und lässt sich hier nicht einzeln löschen. Lösche ihn in dem Kalender, aus dem er stammt.',
      'other': 'Der Server hat das Löschen nicht angenommen.',
    });
    return '$_temp0';
  }

  @override
  String get eventSavedRemindersMissing =>
      'Der Termin ist gespeichert, die Erinnerungen noch nicht. „Speichern“ versucht es noch einmal.';

  @override
  String get eventRemindersRefused =>
      'Der Termin ist gespeichert. Die Erinnerungen hat der Server nicht übernommen.';

  @override
  String get eventSavedCalendarLater =>
      'Gespeichert. Der Kalender folgt beim nächsten Abgleich.';

  @override
  String get eventDeleted => 'Termin gelöscht';

  @override
  String get eventDiscardTitle => 'Eingaben verwerfen?';

  @override
  String get eventDiscardConfirm => 'Verwerfen';

  @override
  String eventCutLooseTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count einzeln geänderte Termine lösen sich von der Serie',
      one: 'Ein einzeln geänderter Termin löst sich von der Serie',
    );
    return '$_temp0';
  }

  @override
  String eventCutLooseBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Sie passen nicht mehr zu den neuen Tagen der Serie und bleiben als einzelne Termine an ihrem Tag bestehen.',
      one: 'Er passt nicht mehr zu den neuen Tagen der Serie und bleibt als einzelner Termin an seinem Tag bestehen.',
    );
    return '$_temp0';
  }

  @override
  String get eventCutLooseConfirm => 'Serie ändern';

  @override
  String get eventScopeEditTitle => 'Was soll geändert werden?';

  @override
  String get eventScopeDeleteTitle => 'Was soll gelöscht werden?';

  @override
  String eventScope(String scope) {
    String _temp0 = intl.Intl.selectLogic(scope, {
      'thisOnly': 'Nur dieser Termin',
      'following': 'Dieser und alle folgenden',
      'all': 'Alle Termine der Serie',
      'other': 'Dieser Termin',
    });
    return '$_temp0';
  }

  @override
  String eventDeleteConfirm(String title) {
    return '„$title“ löschen?';
  }

  @override
  String eventDeleteConfirmDetail(String scope) {
    String _temp0 = intl.Intl.selectLogic(scope, {
      'thisOnly': 'Nur dieser Termin der Serie wird gelöscht.',
      'following':
          'Dieser und alle folgenden Termine der Serie werden gelöscht.',
      'all': 'Die ganze Serie wird gelöscht.',
      'other': 'Der Termin wird für den ganzen Haushalt gelöscht.',
    });
    return '$_temp0';
  }

  @override
  String eventLock(String lock) {
    String _temp0 = intl.Intl.selectLogic(lock, {
      'birthday': 'Geburtstage und Namenstage werden unter „Geburtstage“ geführt und dort geändert.',
      'readOnly': 'Der Kalender ist für dieses Konto nur lesbar.',
      'notOwner': 'Du kannst nur Termine ändern, die du angelegt hast oder denen du zugewiesen bist.',
      'other': 'Dieser Termin lässt sich hier nicht ändern.',
    });
    return '$_temp0';
  }

  @override
  String get eventEditInWeb => 'In der Web-App bearbeiten';

  @override
  String get eventChangedElsewhere =>
      'Diesen Termin gibt es so nicht mehr. Er wurde gelöscht oder seine Serie geändert.';

  @override
  String get eventFormLoading => 'Termin wird geladen …';

  @override
  String rewardPoints(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Punkte',
      one: '1 Punkt',
    );
    return '$_temp0';
  }

  @override
  String get moreAreasTitle => 'Bereiche';

  @override
  String get rewardsTabOverview => 'Übersicht';

  @override
  String get rewardsTabCatalog => 'Prämien';

  @override
  String get rewardsTabHistory => 'Verlauf';

  @override
  String get rewardsOpenInWeb => 'In der Web-App öffnen';

  @override
  String get rewardsNotLoadedTitle => 'Noch nicht geladen';

  @override
  String get rewardsNotLoadedBody =>
      'Die Belohnungen konnten noch nicht geladen werden. Sobald eine Verbindung besteht, erscheinen sie hier.';

  @override
  String get rewardsReadFailed =>
      'Die Belohnungen konnten nicht geladen werden. Du siehst den letzten Stand.';

  @override
  String get rewardsReadOnlyNotice =>
      'Dieses Konto darf die Belohnungen nur lesen. Einlösen und Zurückziehen sind hier nicht möglich.';

  @override
  String get rewardsUnsettledNotice =>
      'Bei der letzten Anfrage ist noch ungeklärt, ob sie angekommen ist. Bis das feststeht, lässt sich nichts weiter einlösen oder zurückziehen.';

  @override
  String get rewardsUnsettledCheck => 'Jetzt prüfen';

  @override
  String get rewardsYourPoints => 'Dein Punktestand';

  @override
  String rewardsGoalNext(String name) {
    return 'Nächstes Ziel: $name';
  }

  @override
  String rewardsGoalMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'noch $count Punkte',
      one: 'noch 1 Punkt',
    );
    return '$_temp0';
  }

  @override
  String get rewardsGoalReached =>
      'Deine Punkte reichen für jede Prämie. Du kannst jetzt einlösen.';

  @override
  String get rewardsNotParticipating =>
      'Du nimmst am Punktesystem nicht teil. Wer teilnimmt, legt ein Admin fest.';

  @override
  String get rewardsNobodyTitle => 'Noch sammelt niemand Punkte';

  @override
  String get rewardsNobodyBody =>
      'Wer am Punktesystem teilnimmt, legt ein Admin fest.';

  @override
  String get rewardsOthersTitle => 'Punktestände';

  @override
  String get rewardsOpenRequestsTitle => 'Offene Anfragen';

  @override
  String rewardsDecidedRequestsTitle(int count) {
    return 'Entschiedene Anfragen ($count)';
  }

  @override
  String rewardsHouseholdPending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Im Haushalt sind $count Anfragen offen',
      one: 'Im Haushalt ist 1 Anfrage offen',
    );
    return '$_temp0';
  }

  @override
  String get rewardsHouseholdPendingHint =>
      'Antippen, um sie zu erfüllen oder abzulehnen.';

  @override
  String get rewardDecideTitle => 'Anfragen entscheiden';

  @override
  String get rewardDecideNone => 'Im Haushalt ist gerade keine Anfrage offen.';

  @override
  String get rewardDecideFulfill => 'Erfüllen';

  @override
  String get rewardDecideReject => 'Ablehnen';

  @override
  String rewardDecideBalance(int points) {
    String _temp0 = intl.Intl.pluralLogic(
      points,
      locale: localeName,
      other: '$points Punkte',
      one: '1 Punkt',
    );
    return 'Danach $_temp0';
  }

  @override
  String rewardDecideFulfilled(String reward, String person) {
    return '„$reward“ für $person erfüllt.';
  }

  @override
  String rewardDecideRejected(String reward, String person) {
    return '„$reward“ für $person abgelehnt.';
  }

  @override
  String rewardDecideSoldOut(String reward) {
    return '„$reward“ ist vergriffen: Der Server hat die Anfrage abgelehnt, die Punkte sind zurück.';
  }

  @override
  String get rewardDecideAlready => 'Die Anfrage war schon entschieden.';

  @override
  String get rewardDecideGone => 'Die Anfrage gibt es nicht mehr.';

  @override
  String get rewardDecideNeedsAdmin =>
      'Zum Entscheiden melde zuerst die Verwaltung an (Mehr → Verwaltung).';

  @override
  String get rewardDecideAccept => 'Annehmen';

  @override
  String rewardDecideMoneyBalance(String amount) {
    return 'Taschengeld jetzt: $amount';
  }

  @override
  String rewardDecideMoneyFulfilled(String kind, String amount, String person) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'withdrawal': 'Auszahlung',
      'other': 'Einzahlung',
    });
    return '$_temp0 von $amount für $person angenommen.';
  }

  @override
  String rewardDecideMoneyRejected(String kind, String amount, String person) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'withdrawal': 'Auszahlung',
      'other': 'Einzahlung',
    });
    return '$_temp0 von $amount für $person abgelehnt.';
  }

  @override
  String get rewardDecideNotCovered =>
      'Das Guthaben reicht für diese Auszahlung nicht mehr. Die Anfrage bleibt offen.';

  @override
  String get rewardDecideTooLarge =>
      'Das Guthaben würde zu groß. Die Anfrage bleibt offen.';

  @override
  String get rewardDecideDeactivated =>
      'Dieses Konto ist deaktiviert und wird nur noch ausgezahlt. Die Anfrage wurde zurückgezogen.';

  @override
  String get rewardDecideUndone =>
      'Die Entscheidung ist zurückgenommen, die Anfrage wieder offen.';

  @override
  String get rewardDecideUndoExpired =>
      'Zurücknehmen geht nur in den ersten 10 Minuten nach der Entscheidung.';

  @override
  String get rewardDecideUndoNotAllowed =>
      'Zurücknehmen kann nur, wer entschieden hat.';

  @override
  String get rewardDecideUndoNotCovered =>
      'Das Guthaben lässt das Zurücknehmen nicht mehr zu.';

  @override
  String get rewardDecideUndoOpen => 'Die Anfrage ist schon wieder offen.';

  @override
  String get rewardBonusTitle => 'Bonus vergeben';

  @override
  String get rewardBonusMember => 'Mitglied';

  @override
  String get rewardBonusKindCredit => 'Gutschrift';

  @override
  String get rewardBonusKindDebit => 'Abzug';

  @override
  String get rewardBonusPoints => 'Punkte';

  @override
  String get rewardBonusPointsRange => '1 bis 1.000.000 Punkte';

  @override
  String rewardBonusAfter(String points) {
    return 'Danach $points';
  }

  @override
  String get rewardBonusReason => 'Grund (optional)';

  @override
  String get rewardBonusReasonHint => 'z. B. besonders geholfen';

  @override
  String get rewardBonusCredit => 'Gutschreiben';

  @override
  String get rewardBonusDebit => 'Abziehen';

  @override
  String rewardBonusCredited(String points, String person) {
    return '$points für $person gutgeschrieben.';
  }

  @override
  String rewardBonusDebited(String points, String person) {
    return '$points von $person abgezogen.';
  }

  @override
  String rewardBonusNotParticipating(String person) {
    return '$person nimmt nicht an den Belohnungen teil; nichts gebucht.';
  }

  @override
  String get rewardBonusNeedsAdmin =>
      'Zum Buchen melde zuerst die Verwaltung an (Mehr → Verwaltung).';

  @override
  String get rewardAdminTitle => 'Prämien verwalten';

  @override
  String get rewardAdminAdd => 'Prämie hinzufügen';

  @override
  String get rewardAdminEditTitle => 'Prämie bearbeiten';

  @override
  String get rewardAdminNone => 'Noch keine Prämien. Lege die erste an.';

  @override
  String get rewardAdminHidden => 'Ausgeblendet';

  @override
  String get rewardAdminUnlimited => 'unbegrenzt';

  @override
  String rewardAdminUnits(int quantity, int remaining) {
    return '$quantity Stück, noch $remaining';
  }

  @override
  String get rewardAdminIcon => 'Symbol';

  @override
  String get rewardAdminIconTooLong => 'Nur ein Symbol';

  @override
  String get rewardAdminName => 'Name';

  @override
  String get rewardAdminNameHint => 'z. B. Kinoabend';

  @override
  String get rewardAdminNameMissing => 'Bitte einen Namen eingeben.';

  @override
  String get rewardAdminCost => 'Kosten (Punkte)';

  @override
  String get rewardAdminCostRange =>
      'Bitte Kosten von 1 bis 1.000.000 Punkten eingeben.';

  @override
  String get rewardAdminQuantity => 'Stückzahl';

  @override
  String get rewardAdminQuantityHint =>
      'Leer lassen für unbegrenzt. Die Anzahl gilt für den ganzen Haushalt.';

  @override
  String get rewardAdminQuantityRange =>
      'Bitte eine Stückzahl von 1 bis 1.000.000 eingeben oder das Feld leer lassen.';

  @override
  String get rewardAdminDescription => 'Beschreibung';

  @override
  String get rewardAdminDescriptionHint => 'Optionale Details';

  @override
  String get rewardAdminActive => 'Im Katalog sichtbar';

  @override
  String get rewardAdminActiveHint =>
      'Eine ausgeblendete Prämie kann niemand anfragen.';

  @override
  String rewardAdminDeleteTitle(String reward) {
    return '„$reward“ wirklich löschen?';
  }

  @override
  String get rewardAdminDeleteBody =>
      'Die Prämie verschwindet aus dem Katalog und kann nicht mehr angefragt werden. Offene Anfragen bleiben entscheidbar, erfüllte Einlösungen und der Verlauf bleiben unberührt.';

  @override
  String rewardAdminDeleted(String reward) {
    return '„$reward“ gelöscht.';
  }

  @override
  String rewardAdminSaved(String reward) {
    return '„$reward“ gespeichert.';
  }

  @override
  String rewardAdminCreated(String reward) {
    return '„$reward“ angelegt.';
  }

  @override
  String get rewardAdminGone => 'Die Prämie gibt es nicht mehr.';

  @override
  String get rewardAdminNeedsAdmin =>
      'Zum Verwalten melde zuerst die Verwaltung an (Mehr → Verwaltung).';

  @override
  String get rewardSetupTitle => 'Belohnungen einrichten';

  @override
  String get rewardSetupMembers => 'Teilnehmende';

  @override
  String get rewardSetupMembersHint =>
      'Wähle, wer Punkte sammeln kann. Nur aktivierte Mitglieder erscheinen in der Übersicht.';

  @override
  String get rewardSetupPoints => 'Punkte';

  @override
  String get rewardSetupApproval => 'Freigabe durch Eltern erforderlich';

  @override
  String get rewardSetupApprovalHint =>
      'Einlösungen müssen von einem Administrator bestätigt werden. Ist die Option aus, werden sie sofort gutgeschrieben.';

  @override
  String get rewardSetupLateDecay => 'Punkteverfall bei Verspätung';

  @override
  String get rewardSetupLateDecayHint =>
      'Pro überfälligem Kalendertag 1 Punkt weniger, mindestens 1 Punkt bleibt. Eine geänderte Fälligkeit zählt ab dem Abhaken.';

  @override
  String get rewardSetupDefaultPoints => 'Punkte für neue Aufgaben';

  @override
  String get rewardSetupDefaultPointsHint =>
      'Neue Aufgaben werden mit diesem Punktwert vorbelegt; er lässt sich pro Aufgabe überschreiben. 0 = kein Standard, das Punktefeld bleibt leer.';

  @override
  String get rewardSetupPointsRange =>
      'Bitte eine ganze Zahl zwischen 0 und 10.000 eingeben.';

  @override
  String get rewardSetupSaved => 'Belohnungs-Einstellung gespeichert.';

  @override
  String get rewardSetupPointsSaved => 'Standard-Punkte gespeichert.';

  @override
  String rewardSetupRebaseTitle(int count, int from, int to) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Aufgaben',
      one: '1 Aufgabe',
    );
    return '$_temp0 von $from auf $to Punkte umstellen?';
  }

  @override
  String get rewardSetupRebaseBody =>
      'Betrifft Aufgaben, die noch auf dem alten Standard stehen. Aufgaben mit eigenem Punktwert und bereits erledigte Aufgaben bleiben unverändert.';

  @override
  String get rewardSetupRebaseConfirm => 'Aufgaben umstellen';

  @override
  String rewardSetupRebased(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Aufgaben aktualisiert.',
      one: '1 Aufgabe aktualisiert.',
    );
    return '$_temp0';
  }

  @override
  String get rewardSetupNeedsAdmin =>
      'Zum Einrichten melde zuerst die Verwaltung an (Mehr → Verwaltung).';

  @override
  String get moneyAdminTitle => 'Taschengeld verwalten';

  @override
  String get moneyAdminNone =>
      'Noch hat niemand ein Taschengeldkonto. Eröffne eines für ein Kind, um sein Taschengeld hier zu führen.';

  @override
  String get moneyAdminNoPlan => 'Kein Plan';

  @override
  String get moneyAdminFormer => 'Ehemalig';

  @override
  String get moneyAdminOpen => 'Konto eröffnen';

  @override
  String get moneyAdminOpenTitle => 'Konto eröffnen für';

  @override
  String moneyAdminOpened(String name) {
    return 'Konto für $name eröffnet.';
  }

  @override
  String get moneyAdminClose => 'Konto schließen';

  @override
  String moneyAdminCloseTitle(String name) {
    return 'Konto von $name schließen?';
  }

  @override
  String get moneyAdminCloseBody =>
      'Der Verlauf bleibt erhalten. Ein neu eröffnetes Konto beginnt in der Währung, die der Haushalt dann führt.';

  @override
  String moneyAdminClosed(String name) {
    return 'Konto von $name geschlossen.';
  }

  @override
  String get moneyAdminNotEmpty =>
      'Das Konto lässt sich erst schließen, wenn kein Guthaben, kein Plan und keine offene Anfrage mehr daran hängen.';

  @override
  String get moneyAdminBook => 'Buchen';

  @override
  String moneyAdminBookTitle(String name) {
    return 'Buchen · $name';
  }

  @override
  String moneyAdminBalance(String amount) {
    return 'Taschengeld jetzt: $amount';
  }

  @override
  String get moneyAdminCredit => 'Gutschreiben';

  @override
  String get moneyAdminDebit => 'Abziehen';

  @override
  String moneyAdminAfter(String amount) {
    return 'Danach $amount';
  }

  @override
  String get moneyAdminAmountInvalid =>
      'Bitte einen Betrag über null eingeben, mit nicht mehr Nachkommastellen, als die Währung hat.';

  @override
  String get moneyAdminReason => 'Grund (optional)';

  @override
  String moneyAdminCredited(String amount, String name, String balance) {
    return '$amount für $name gutgeschrieben, jetzt $balance.';
  }

  @override
  String moneyAdminDebited(String amount, String name, String balance) {
    return '$amount von $name abgezogen, jetzt $balance.';
  }

  @override
  String get moneyAdminFormerOnly =>
      'Ehemalige Mitglieder werden nur noch ausgezahlt.';

  @override
  String get moneyAdminNeedsAdmin =>
      'Zum Verwalten des Taschengelds melde zuerst die Verwaltung an (Mehr → Verwaltung).';

  @override
  String get moneyPlanButton => 'Gutschrift nach Plan';

  @override
  String moneyPlanTitle(String name) {
    return 'Gutschrift nach Plan · $name';
  }

  @override
  String get moneyPlanRhythmWeekly => 'Wöchentlich';

  @override
  String get moneyPlanRhythmMonthly => 'Monatlich';

  @override
  String get moneyPlanWeekday => 'Wochentag';

  @override
  String get moneyPlanMonthDay => 'Tag im Monat';

  @override
  String get moneyPlanMonthDayHint =>
      'In kürzeren Monaten wird am letzten Tag gutgeschrieben.';

  @override
  String get moneyPlanPause => 'Plan pausieren';

  @override
  String get moneyPlanEnd => 'Plan beenden';

  @override
  String moneyPlanEndTitle(String name) {
    return 'Plan für $name beenden?';
  }

  @override
  String get moneyPlanEndBody => 'Guthaben und Verlauf bleiben erhalten.';

  @override
  String moneyPlanSaved(String name) {
    return 'Plan für $name gespeichert.';
  }

  @override
  String moneyPlanEnded(String name) {
    return 'Plan für $name beendet.';
  }

  @override
  String get moneyAccountGone => 'Dieses Konto gibt es nicht mehr.';

  @override
  String get moneyAdminBalanceLabel => 'Guthaben';

  @override
  String rewardRequestState(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'open': 'offen',
      'fulfilled': 'eingelöst',
      'rejected': 'abgelehnt',
      'rejectedSoldOut': 'abgelehnt: vergriffen',
      'cancelled': 'zurückgezogen',
      'other': 'Stand unbekannt',
    });
    return '$_temp0';
  }

  @override
  String get rewardRequestWaiting => 'Wartet auf die Zustimmung eines Admins.';

  @override
  String get rewardRequestPointsBack => 'Die Punkte sind zurück.';

  @override
  String rewardRequestedOn(String when) {
    return 'angefragt $when';
  }

  @override
  String get rewardWithdraw => 'Zurückziehen';

  @override
  String get rewardWithdrawn =>
      'Anfrage zurückgezogen. Die Punkte sind zurück.';

  @override
  String get rewardWithdrawUndone => 'Die Anfrage ist wieder offen.';

  @override
  String get rewardWithdrawUndoLost =>
      'Das Rückgängigmachen ist nicht angekommen. Die Anfrage bleibt zurückgezogen.';

  @override
  String get rewardWithdrawLost =>
      'Das Zurückziehen ist nicht angekommen. Versuch es noch einmal.';

  @override
  String get rewardWithdrawUnanswered =>
      'Es ist ungewiss, ob das Zurückziehen angekommen ist. Die App prüft es, sobald eine Verbindung besteht.';

  @override
  String get rewardRedeem => 'Einlösen';

  @override
  String rewardMissing(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Es fehlen $count Punkte',
      one: 'Es fehlt 1 Punkt',
    );
    return '$_temp0';
  }

  @override
  String get rewardSoldOut => 'Vergriffen';

  @override
  String rewardRemaining(int count) {
    return 'Noch $count';
  }

  @override
  String get rewardsCatalogEmptyTitle => 'Noch keine Prämien';

  @override
  String get rewardsCatalogEmptyBody =>
      'Prämien legt ein Admin unter „Prämien verwalten“ an.';

  @override
  String rewardRedeemTitle(String name) {
    return '„$name“ einlösen?';
  }

  @override
  String get rewardRedeemCost => 'Preis';

  @override
  String get rewardRedeemBalanceAfter => 'Punktestand danach';

  @override
  String get rewardRedeemNoteLabel => 'Notiz (wenn du magst)';

  @override
  String get rewardRedeemNeedsApproval =>
      'Ein Admin muss zustimmen. Die Punkte werden sofort abgezogen und kommen zurück, falls die Anfrage abgelehnt wird.';

  @override
  String get rewardRedeemAtOnce => 'Die Prämie wird sofort eingelöst.';

  @override
  String get rewardRedeemRetry => 'Erneut versuchen';

  @override
  String get rewardRedeemSending => 'Wird gesendet …';

  @override
  String get rewardRedeemedPending =>
      'Anfrage gestellt. Ein Admin muss noch zustimmen.';

  @override
  String get rewardRedeemedAtOnce => 'Eingelöst.';

  @override
  String get rewardRedeemUnanswered =>
      'Es ist ungewiss, ob die Anfrage angekommen ist. Du kannst es erneut versuchen: Sie wird höchstens einmal gestellt und die Punkte werden höchstens einmal abgezogen.';

  @override
  String get rewardRedeemRefused => 'Das Einlösen wurde nicht angenommen.';

  @override
  String get rewardRedeemHeld =>
      'Die letzte Anfrage ist noch ungeklärt. Bis das feststeht, lässt sich nichts weiter einlösen.';

  @override
  String rewardFailure(String failure) {
    String _temp0 = intl.Intl.selectLogic(failure, {
      'offline': 'Dafür ist eine Verbindung nötig. Es wurde nichts geändert.',
      'unanswered': 'Der Server hat nicht geantwortet. Ob es angekommen ist, ist ungewiss.',
      'temporary':
          'Der Server kann gerade nicht. Versuch es gleich noch einmal.',
      'rateLimited': 'Zu viele Anfragen. Gleich geht es wieder.',
      'signedOut': 'Die Anmeldung dieses Geräts wurde beendet.',
      'readOnly': 'Dieses Konto darf die Belohnungen nur lesen.',
      'noAccess': 'Dieses Konto hat keinen Zugriff mehr auf die Belohnungen.',
      'forbidden': 'Das ist für dieses Konto nicht erlaubt.',
      'tooFewPoints': 'Die Punkte reichen nicht mehr.',
      'soldOut': 'Diese Prämie ist inzwischen vergriffen.',
      'rewardGone': 'Diese Prämie gibt es nicht mehr.',
      'notParticipating': 'Du nimmst am Punktesystem nicht mehr teil.',
      'alreadyDecided': 'Die Anfrage wurde inzwischen entschieden.',
      'requestGone': 'Diese Anfrage gibt es nicht mehr.',
      'undoExpired': 'Rückgängig geht nur in den ersten 10 Minuten.',
      'other': 'Das wurde vom Server nicht angenommen.',
    });
    return '$_temp0';
  }

  @override
  String get rewardsHistoryAll => 'Alle';

  @override
  String get rewardsHistoryEmpty => 'Noch keine Buchungen';

  @override
  String get rewardsHistoryOlder => 'Ältere Buchungen stehen in der Web-App.';

  @override
  String rewardEntryKind(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'taskDone': 'Aufgabe erledigt',
      'taskReopened': 'Aufgabe wieder geöffnet',
      'bonus': 'Bonus',
      'adjustment': 'Korrektur',
      'redeemed': 'Prämie eingelöst',
      'pointsBack': 'Punkte zurück',
      'other': 'Buchung',
    });
    return '$_temp0';
  }

  @override
  String rewardEntryReopened(String name) {
    return 'Wieder geöffnet: $name';
  }

  @override
  String rewardEntryPointsBack(String name) {
    return 'Punkte zurück: $name';
  }

  @override
  String rewardEntryLate(int full, int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'statt $full, $days Tage zu spät',
      one: 'statt $full, 1 Tag zu spät',
    );
    return '$_temp0';
  }

  @override
  String get taskPointsLabel => 'Punkte';

  @override
  String taskPointsTooMany(int max) {
    return 'Höchstens $max Punkte sind möglich.';
  }

  @override
  String get taskPointsDoneHint =>
      'Schon gutgeschriebene Punkte bleiben, wie sie sind.';

  @override
  String get moduleOffTitle => 'Vom Haushalt abgeschaltet';

  @override
  String get moduleOffBody =>
      'Der Haushalt nutzt diesen Bereich nicht. Ein Admin kann ihn in der Verwaltung unter „Bereiche des Haushalts“ einschalten.';

  @override
  String get showDoneTasks => 'Erledigte zeigen';

  @override
  String get hideDoneTasks => 'Erledigte ausblenden';

  @override
  String get areaNotLoadedBody =>
      'Dieser Bereich konnte noch nicht geladen werden. Sobald eine Verbindung besteht, erscheint er hier.';

  @override
  String get areaReadFailed =>
      'Der Bereich konnte nicht geladen werden. Du siehst den letzten Stand.';

  @override
  String get wasteNextTitle => 'Als Nächstes';

  @override
  String get wasteAllTitle => 'Alle Termine';

  @override
  String get wasteEmptyTitle => 'Keine Abholungen geplant';

  @override
  String get wasteEmptyBody =>
      'Abfallarten und ihre Rhythmen legst du im Menü unter „Abfallarten und Rhythmen“ an, einen Kalender deines Entsorgers liest du unter „Abfuhrkalender“ ein.';

  @override
  String wasteInDays(int days) {
    return 'in $days Tagen';
  }

  @override
  String wasteMovedFrom(String day) {
    return 'verschoben vom $day';
  }

  @override
  String wasteNextLine(String distance, String name) {
    return '$distance: $name';
  }

  @override
  String get scheduleMine => 'Meine';

  @override
  String get scheduleAll => 'Alle';

  @override
  String get scheduleFree => 'Frei';

  @override
  String get scheduleOverride => 'Ausnahme';

  @override
  String scheduleForPerson(String name) {
    return 'Für $name';
  }

  @override
  String get scheduleAddFor => 'Für jemanden eintragen';

  @override
  String get schedulePickPerson => 'Für wen?';

  @override
  String get schedulePerson => 'Person';

  @override
  String get scheduleAdminNeedsAdmin =>
      'Die Tage und Muster anderer ändert ein Admin mit angemeldeter Verwaltung (Mehr → Verwaltung).';

  @override
  String get scheduleExtra => 'Zusatzschicht';

  @override
  String get scheduleEmptyTitle => 'Keine Schichten geplant';

  @override
  String get scheduleEmptyBody =>
      'Ein Muster legst du im Menü unter „Muster“ an.';

  @override
  String get scheduleAdd => 'Eintrag hinzufügen';

  @override
  String get scheduleAddOverrideHint =>
      'Ein Tag oder Zeitraum anders als im Muster, auch frei.';

  @override
  String get scheduleAddExtraHint =>
      'Kommt zu dem dazu, was der Tag ohnehin hat.';

  @override
  String get scheduleFrom => 'Von';

  @override
  String get scheduleTo => 'Bis';

  @override
  String get scheduleDay => 'Tag';

  @override
  String get scheduleShiftType => 'Schichtart';

  @override
  String get scheduleNote => 'Notiz';

  @override
  String get scheduleExtraLead => 'Erinnerung';

  @override
  String get scheduleExtraLeadDefault => 'Wie für alle Schichten';

  @override
  String get scheduleNoTypes =>
      'Der Haushalt hat noch keine Schichtart. Lege eine unter „Schichtarten und Zusatzfelder“ im Menü des Schichtplans an.';

  @override
  String get scheduleFaultType => 'Wähle eine Schichtart.';

  @override
  String scheduleFaultSpan(int days) {
    return 'Höchstens $days Tage auf einmal.';
  }

  @override
  String scheduleFillTitle(int count) {
    return '$count Tage eintragen?';
  }

  @override
  String get scheduleFillOverrideBody =>
      'Ausnahmen, die es in diesem Zeitraum schon gibt, werden ersetzt, auch ihre Notizen.';

  @override
  String get scheduleFillExtraBody =>
      'Jeder dieser Tage bekommt eine Zusatzschicht.';

  @override
  String get scheduleFillConfirm => 'Eintragen';

  @override
  String get scheduleClear => 'Ausnahme entfernen';

  @override
  String get scheduleClearTitle => 'Ausnahme entfernen?';

  @override
  String get scheduleClearBody =>
      'Danach gilt wieder, was das Muster für den Tag vorsieht.';

  @override
  String scheduleClearSpanTitle(int count) {
    return 'Ausnahmen von $count Tagen entfernen?';
  }

  @override
  String get scheduleClearSpanBody =>
      'Danach gilt an diesen Tagen wieder, was das Muster vorsieht.';

  @override
  String get scheduleClearConfirm => 'Entfernen';

  @override
  String get scheduleExtraDeleteTitle => 'Zusatzschicht löschen?';

  @override
  String scheduleBeyond(String day) {
    return 'Gespeichert. Die App zeigt den Schichtplan bis zum $day.';
  }

  @override
  String get scheduleFailReadOnly => 'Du darfst den Schichtplan nur lesen.';

  @override
  String get scheduleFailNoAccess =>
      'Du hast keinen Zugriff mehr auf den Schichtplan.';

  @override
  String get scheduleFailTypeGone =>
      'Die Schichtart gibt es nicht mehr. Der Schichtplan wird neu geladen.';

  @override
  String get scheduleFailExtraGone => 'Die Zusatzschicht gibt es nicht mehr.';

  @override
  String get scheduleFailReversed => 'Bis liegt vor Von.';

  @override
  String get scheduleFailInvalid =>
      'Der Server nimmt die Eingabe so nicht an. Der Schichtplan wird neu geladen.';

  @override
  String get scheduleSetupTitle => 'Schichtarten und Zusatzfelder';

  @override
  String get scheduleTypesHeader => 'Schichtarten';

  @override
  String get scheduleFieldsHeader => 'Zusatzfelder';

  @override
  String get scheduleTypeAdd => 'Schichtart hinzufügen';

  @override
  String get scheduleFieldAdd => 'Zusatzfeld hinzufügen';

  @override
  String get scheduleTypesEmpty => 'Noch keine Schichtart.';

  @override
  String get scheduleFieldsEmpty =>
      'Noch kein Zusatzfeld. Ein Zusatzfeld fragt an jeder Schicht einer Schichtart nach einer Angabe, etwa der Station.';

  @override
  String scheduleOwnedBy(String name) {
    return 'von $name';
  }

  @override
  String get scheduleOwnedByOther => 'von jemand anderem';

  @override
  String get scheduleOrphaned => 'ohne Besitzer';

  @override
  String get scheduleTypeNew => 'Neue Schichtart';

  @override
  String get scheduleTypeName => 'Name';

  @override
  String get scheduleTypeCode => 'Kürzel';

  @override
  String get scheduleTypeTimes => 'Feste Zeiten';

  @override
  String get scheduleTypeStart => 'Beginn';

  @override
  String get scheduleTypeEnd => 'Ende';

  @override
  String get scheduleTypeColor => 'Farbe';

  @override
  String get scheduleTypeFieldAttach => 'Zusatzfeld anhängen';

  @override
  String get scheduleTypeFieldOverlay => 'In der Übersicht der Web-App zeigen';

  @override
  String scheduleTypeFieldUp(String name) {
    return '„$name“ nach oben';
  }

  @override
  String scheduleTypeFieldDown(String name) {
    return '„$name“ nach unten';
  }

  @override
  String scheduleTypeFieldDetach(String name) {
    return '„$name“ lösen';
  }

  @override
  String get scheduleTypeNoFields =>
      'Zusatzfelder legst du auf der Seite unter „Zusatzfelder“ an.';

  @override
  String get scheduleTypeMadeNoFields =>
      'Die Schichtart ist angelegt, ihre Zusatzfelder noch nicht. „Speichern“ versucht es noch einmal.';

  @override
  String get scheduleFaultName => 'Der Name fehlt.';

  @override
  String scheduleTypeDeleteTitle(String name) {
    return 'Schichtart „$name“ löschen?';
  }

  @override
  String get scheduleTypeDeleteBody =>
      'Sie steht danach nicht mehr zur Wahl. Solange sie in einem Muster, einer Ausnahme oder einer Zusatzschicht steht, lässt sie sich nicht löschen.';

  @override
  String get scheduleFieldNew => 'Neues Zusatzfeld';

  @override
  String get scheduleFieldEdit => 'Zusatzfeld';

  @override
  String scheduleFieldDeleteTitle(String name) {
    return 'Zusatzfeld „$name“ löschen?';
  }

  @override
  String get scheduleFieldDeleteBody =>
      'Es verschwindet aus allen Schichtarten, und was an Schichten dafür eingetragen ist, wird gelöscht, auch bei anderen Mitgliedern.';

  @override
  String get scheduleFailNotCreator =>
      'Ändern kann das nur, wer es angelegt hat.';

  @override
  String get scheduleFailTypeInUse =>
      'Die Schichtart wird noch benutzt: in einem Muster, einer Ausnahme oder einer Zusatzschicht.';

  @override
  String get scheduleFailFieldGone =>
      'Das Zusatzfeld gibt es nicht mehr. Der Schichtplan wird neu geladen.';

  @override
  String get schedulePatternsTitle => 'Muster';

  @override
  String get schedulePatternsHint =>
      'Ein Muster wiederholt deine Schichten in einem festen Zyklus. In der Web-App heißt es „Schichtplan“.';

  @override
  String get schedulePatternsEmpty => 'Noch kein Muster.';

  @override
  String schedulePatternsHintFor(String name) {
    return 'Ein Muster wiederholt die Schichten von $name in einem festen Zyklus. In der Web-App heißt es „Schichtplan“.';
  }

  @override
  String get schedulePatternAdd => 'Muster hinzufügen';

  @override
  String schedulePatternLine(int count, String day) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Tage',
      one: '1 Tag',
    );
    return '$_temp0 · Beginn $day';
  }

  @override
  String schedulePatternValidFromLine(String day) {
    return 'Gültig ab $day';
  }

  @override
  String schedulePatternValidUntilLine(String day) {
    return 'Gültig bis $day';
  }

  @override
  String schedulePatternValidSpanLine(String from, String until) {
    return 'Gültig $from – $until';
  }

  @override
  String get schedulePatternInactive => 'Nicht aktiv';

  @override
  String get schedulePatternWins => 'Hat heute Vorrang';

  @override
  String schedulePatternHidden(String name) {
    return 'Heute verdeckt von „$name“';
  }

  @override
  String get schedulePatternNoTypes =>
      'Für die Tage eines Musters braucht der Haushalt eine Schichtart. Lege sie unter „Schichtarten und Zusatzfelder“ an.';

  @override
  String get schedulePatternNew => 'Neues Muster';

  @override
  String get schedulePatternEdit => 'Muster';

  @override
  String get schedulePatternAnchor => 'Zyklus beginnt am';

  @override
  String get schedulePatternCycle => 'Zykluslänge in Tagen';

  @override
  String get schedulePatternActive => 'Aktiv';

  @override
  String get schedulePatternActiveHint =>
      'Ein ausgeschaltetes Muster bleibt gespeichert und zeigt keine Tage.';

  @override
  String get schedulePatternValidFrom => 'Gültig ab';

  @override
  String get schedulePatternValidUntil => 'Gültig bis';

  @override
  String get schedulePatternNoDay => 'Kein Datum';

  @override
  String schedulePatternClearDay(String label) {
    return '„$label“ leeren';
  }

  @override
  String get schedulePatternDays => 'Zyklustage';

  @override
  String schedulePatternDaysHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Der Zyklus wiederholt sich alle $count Tage ab seinem Beginn; Tage davor folgen demselben Rhythmus rückwärts.',
      one: 'Der Zyklus wiederholt sich jeden Tag.',
    );
    return '$_temp0';
  }

  @override
  String schedulePatternDayHeader(int number, String day) {
    return 'Tag $number · $day';
  }

  @override
  String get schedulePatternShiftAdd => 'Schicht hinzufügen';

  @override
  String schedulePatternShiftAddAt(int number) {
    return 'Schicht an Tag $number hinzufügen';
  }

  @override
  String schedulePatternShiftRemove(int number) {
    return 'Schicht an Tag $number entfernen';
  }

  @override
  String schedulePatternDropped(int from, int to) {
    return 'Die Tage $from bis $to entfallen beim Speichern mit ihren Schichten.';
  }

  @override
  String schedulePatternDroppedOne(int number) {
    return 'Tag $number entfällt beim Speichern mit seinen Schichten.';
  }

  @override
  String schedulePatternFaultCycle(int max) {
    return 'Ein Zyklus hat 1 bis $max Tage.';
  }

  @override
  String get schedulePatternFaultWindow =>
      '„Gültig ab“ liegt nach „Gültig bis“.';

  @override
  String schedulePatternFaultShifts(int max) {
    return 'Ein Muster fasst höchstens $max Schichten.';
  }

  @override
  String schedulePatternOverlapTitle(String name) {
    return 'Überschneidung mit „$name“';
  }

  @override
  String get schedulePatternOverlapBody =>
      'Beide Muster wären zur selben Zeit aktiv. Es gilt dann das mit dem späteren „Gültig ab“, sonst das neuere. Das andere bleibt gespeichert, zeigt dort aber keine Tage.';

  @override
  String get schedulePatternOverlapConfirm => 'Trotzdem speichern';

  @override
  String get schedulePatternMadeNoDays =>
      'Das Muster ist angelegt, seine Zyklustage noch nicht. „Speichern“ versucht es noch einmal.';

  @override
  String schedulePatternDeleteTitle(String name) {
    return 'Muster „$name“ löschen?';
  }

  @override
  String get schedulePatternDeleteBody =>
      'Seine Tage verschwinden aus dem Schichtplan. Ausnahmen und Zusatzschichten bleiben.';

  @override
  String get schedulePatternGoneTitle => 'Das Muster gibt es nicht mehr.';

  @override
  String get scheduleFailPatternGone =>
      'Das Muster gibt es nicht mehr. Der Schichtplan wird neu geladen.';

  @override
  String get scheduleFailCycleConflict =>
      'Am Server stehen noch Schichten hinter dem Ende des Zyklus. Der Schichtplan wird neu geladen; versuche es danach noch einmal.';

  @override
  String get notesSearch => 'Notizen durchsuchen';

  @override
  String get notesEmptyTitle => 'Noch keine Notizen';

  @override
  String get notesEmptyBody => 'Lege mit „Neue Notiz“ die erste an.';

  @override
  String get notesNothingFound => 'Nichts gefunden';

  @override
  String get noteNew => 'Neue Notiz';

  @override
  String get noteEdit => 'Notiz bearbeiten';

  @override
  String get noteTitleLabel => 'Titel';

  @override
  String get noteContentLabel => 'Text';

  @override
  String get noteContentHint =>
      'Eine Zeile wie „- [ ] Milch“ wird zum Kästchen.';

  @override
  String get noteColorLabel => 'Farbe';

  @override
  String get notePrivateLabel => 'Nur für mich';

  @override
  String get notePrivateHint => 'Andere im Haushalt sehen die Notiz nicht.';

  @override
  String get noteLockLabel => 'Bearbeiten sperren';

  @override
  String get noteLockHint =>
      'Nur du und Administratoren können diese Notiz ändern, anpinnen oder löschen, auch die Haken einer Checkliste. Alle anderen können sie weiterhin lesen.';

  @override
  String get noteLinkNoApp =>
      'Auf diesem Gerät kann nichts diesen Link öffnen.';

  @override
  String get notePrivate => 'Privat';

  @override
  String get noteLocked => 'Gesperrt';

  @override
  String get notePinned => 'Angepinnt';

  @override
  String get notePin => 'Anpinnen';

  @override
  String get noteUnpin => 'Loslösen';

  @override
  String get noteDeleteTitle => 'Notiz löschen?';

  @override
  String get noteDeleteBody =>
      'Das lässt sich in der App nicht rückgängig machen.';

  @override
  String noteBy(String name) {
    return 'von $name';
  }

  @override
  String noteChangedOn(String date) {
    return 'Geändert am $date';
  }

  @override
  String get noteContentMissing => 'Der Text fehlt.';

  @override
  String get noteContentTooLong =>
      'Der Text darf höchstens 5000 Zeichen haben.';

  @override
  String get noteTitleTooLong => 'Der Titel darf höchstens 200 Zeichen haben.';

  @override
  String get noteLockedHint =>
      'Diese Notiz ist gesperrt. Nur wer sie geschrieben hat, kann sie ändern.';

  @override
  String get noteFailOffline => 'Das geht nur mit Verbindung.';

  @override
  String get noteFailUnanswered =>
      'Es kam keine Antwort. Ob die Änderung angekommen ist, zeigt sich gleich.';

  @override
  String get noteFailTemporary =>
      'Der Server kann gerade nicht. Versuch es gleich noch einmal.';

  @override
  String get noteFailSignedOut => 'Die Anmeldung ist beendet.';

  @override
  String get noteFailReadOnly => 'Du darfst Notizen nur lesen.';

  @override
  String get noteFailNoAccess => 'Du hast keinen Zugriff mehr auf die Notizen.';

  @override
  String get noteFailNotOwner => 'Du darfst nur eigene Notizen ändern.';

  @override
  String get noteFailLocked => 'Die Notiz ist gesperrt.';

  @override
  String get noteFailGone => 'Die Notiz gibt es nicht mehr.';

  @override
  String get noteFailChanged =>
      'Die Notiz wurde inzwischen geändert. Sie wird neu geladen.';

  @override
  String get noteFailInvalid => 'Der Server nimmt den Text so nicht an.';

  @override
  String get noteFailRefused => 'Der Server hat die Änderung abgelehnt.';

  @override
  String get noteFailNameTaken =>
      'Eine Kategorie mit diesem Namen gibt es schon.';

  @override
  String get noteFailCategoryGone => 'Die Kategorie gibt es nicht mehr.';

  @override
  String get noteFailCategoryMissing =>
      'Eine der gewählten Kategorien gibt es nicht mehr.';

  @override
  String get noteFailHouseholdRefused =>
      'Du darfst die Kategorien des Haushalts nicht verwalten.';

  @override
  String get noteCategories => 'Kategorien';

  @override
  String get noteCategoriesFilter => 'Nach Kategorien filtern';

  @override
  String get notesFilterCreator => 'Erstellt von';

  @override
  String get noteCategoriesAssign => 'Kategorien zuordnen';

  @override
  String get noteCategoriesEmpty => 'Noch keine Kategorien.';

  @override
  String get noteCategoryHousehold => 'Haushalt';

  @override
  String get noteCategoryPersonal => 'Persönlich';

  @override
  String get noteCategoryNew => 'Neue Kategorie';

  @override
  String get noteCategoryEdit => 'Kategorie ändern';

  @override
  String get noteCategoryName => 'Name';

  @override
  String get noteCategoryNameMissing => 'Der Name fehlt.';

  @override
  String get noteCategoryScope => 'Kategorietyp';

  @override
  String get noteCategoryScopeHelp =>
      'Persönliche Kategorien siehst und verwaltest nur du. Notizen darin bleiben für den ganzen Haushalt sichtbar. Haushaltskategorien können alle Mitglieder verwenden.';

  @override
  String get noteCategoriesPersonalHint =>
      'Hier verwaltest du deine persönlichen Kategorien. Nur du siehst sie; Notizen darin sind für den ganzen Haushalt sichtbar. Haushaltskategorien kannst du verwenden, aber nicht verwalten.';

  @override
  String get noteCategoriesManageHint =>
      'Antippen, um umzubenennen oder zu löschen. Am Griff ziehen, um zu ordnen.';

  @override
  String get noteCategoryMove => 'Verschieben';

  @override
  String get noteCategoryDeleteBody =>
      'Die Kategorie wird aus allen Notizen und den Filtern der Übersicht entfernt. Die Notizen selbst bleiben unverändert.';

  @override
  String noteCategoryScoped(String name, String scope) {
    return '$name ($scope)';
  }

  @override
  String noteCategoryDeleteTitle(String name) {
    return 'Kategorie „$name“ löschen?';
  }

  @override
  String get noteFormatBar => 'Textformatierung';

  @override
  String get noteFormatBold => 'Fett';

  @override
  String get noteFormatItalic => 'Kursiv';

  @override
  String get noteFormatUnderline => 'Unterstrichen';

  @override
  String get noteFormatStrikethrough => 'Durchgestrichen';

  @override
  String get noteFormatHeading => 'Überschrift';

  @override
  String get noteFormatList => 'Aufzählung';

  @override
  String get noteFormatOrderedList => 'Nummerierte Liste';

  @override
  String get noteFormatChecklist => 'Checkliste';

  @override
  String get noteFormatLink => 'Link';

  @override
  String get noteFormatCode => 'Code';

  @override
  String get noteFormatQuote => 'Zitat';

  @override
  String get noteFormatDivider => 'Trennlinie';

  @override
  String get noteFormatWordText => 'Text';

  @override
  String get noteFormatWordCode => 'Code';

  @override
  String get noteFormatWordLinkText => 'Linktext';

  @override
  String get noteFormatWordUrl => 'url';

  @override
  String get contactsSearch => 'Kontakte durchsuchen';

  @override
  String get contactsEmptyTitle => 'Noch keine Kontakte';

  @override
  String get contactsCategoryDoctor => 'Arzt';

  @override
  String get contactsCategorySchool => 'Schule';

  @override
  String get contactsCategoryAuthority => 'Behörde';

  @override
  String get contactsCategoryInsurance => 'Versicherung';

  @override
  String get contactsCategoryCraftsman => 'Handwerker';

  @override
  String get contactsCategoryEmergency => 'Notfall';

  @override
  String get contactsCategoryOther => 'Sonstiges';

  @override
  String get contactPhone => 'Telefon';

  @override
  String get contactEmail => 'E-Mail';

  @override
  String get contactAddress => 'Anschrift';

  @override
  String get contactWebsite => 'Webseite';

  @override
  String get contactBirthday => 'Geburtstag';

  @override
  String get contactNotes => 'Notiz';

  @override
  String get contactCopied => 'Kopiert';

  @override
  String get contactNoApp => 'Auf diesem Gerät kann das nichts öffnen.';

  @override
  String get contactMember => 'Mitglied des Haushalts';

  @override
  String get contactGone => 'Den Kontakt gibt es nicht mehr.';

  @override
  String get contactNew => 'Neuer Kontakt';

  @override
  String get contactEdit => 'Kontakt ändern';

  @override
  String get contactsEmptyCreate => 'Kontakt anlegen';

  @override
  String get contactsCategories => 'Kategorien';

  @override
  String get contactFirstName => 'Vorname';

  @override
  String get contactLastName => 'Nachname';

  @override
  String get contactNameMissing => 'Vorname oder Nachname fehlt.';

  @override
  String get contactNameTooLong => 'Der Name darf höchstens 200 Zeichen haben.';

  @override
  String get contactCategory => 'Kategorie';

  @override
  String get contactCategoryMissing =>
      'Diese Kategorie gibt es nicht mehr. Wähle eine andere.';

  @override
  String get contactPhones => 'Telefonnummern';

  @override
  String get contactEmails => 'E-Mail-Adressen';

  @override
  String get contactPhoneNumber => 'Nummer';

  @override
  String get contactEmailAddress => 'Adresse';

  @override
  String get contactEntryLabel => 'Bezeichnung';

  @override
  String get contactPhoneAdd => 'Nummer hinzufügen';

  @override
  String get contactEmailAdd => 'Adresse hinzufügen';

  @override
  String get contactEntryRemove => 'Entfernen';

  @override
  String get contactEmailInvalid => 'Das ist keine E-Mail-Adresse.';

  @override
  String get contactEmailsLocked =>
      'Die E-Mail-Adressen eines Haushaltsmitglieds ändert das Mitglied selbst unter „Mein Profil“ oder ein Admin in der Verwaltung.';

  @override
  String get contactAddressesFixed =>
      'Diese Anschrift kommt aus einem verbundenen Adressbuch. Die App lässt sie, wie sie ist.';

  @override
  String get contactBirthdayNone => 'Nicht angegeben';

  @override
  String get contactBirthdayYearUnknown => 'Jahr unbekannt';

  @override
  String get contactBirthdayClear => 'Geburtstag entfernen';

  @override
  String get contactDeleteTitle => 'Kontakt löschen?';

  @override
  String get contactFailReadOnly => 'Du darfst Kontakte nur lesen.';

  @override
  String get contactFailNoAccess =>
      'Du hast keinen Zugriff mehr auf die Kontakte.';

  @override
  String get contactFailAlreadyDeleted => 'Der Kontakt war schon gelöscht.';

  @override
  String get contactFailCategoryGone => 'Die Kategorie gibt es nicht mehr.';

  @override
  String get contactFailMember =>
      'Der Kontakt gehört zu einem Haushaltsmitglied und lässt sich nicht löschen.';

  @override
  String get contactFailEmailProtected =>
      'Die E-Mail-Adressen gehören zu einem Haushaltsmitglied und lassen sich hier nicht ändern.';

  @override
  String get contactFailNameTaken =>
      'Eine Kategorie mit diesem Namen gibt es schon.';

  @override
  String contactFailInUse(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Kontakte benutzen diese Kategorie noch.',
      one: 'Ein Kontakt benutzt diese Kategorie noch.',
    );
    return '$_temp0';
  }

  @override
  String get contactFailInUseSome => 'Kontakte benutzen diese Kategorie noch.';

  @override
  String get contactFailLastCategory =>
      'Die letzte Kategorie lässt sich nicht löschen.';

  @override
  String get contactFailInvalid => 'Der Server nimmt die Eingaben so nicht an.';

  @override
  String get contactCategoryNew => 'Neue Kategorie';

  @override
  String get contactCategoryEdit => 'Kategorie ändern';

  @override
  String get contactCategoryName => 'Name';

  @override
  String get contactCategoryNameMissing => 'Der Name fehlt.';

  @override
  String get contactCategoryColor => 'Farbe';

  @override
  String get contactCategoryNoColor => 'Keine Farbe';

  @override
  String get contactCategoryRenameTitle => 'Eingebaute Kategorie umbenennen?';

  @override
  String get contactCategoryRenameBody =>
      'Ihr Name wird danach nicht mehr übersetzt: Er lautet in jeder Sprache gleich. Das lässt sich nicht zurücknehmen.';

  @override
  String contactCategoryDeleteTitle(String name) {
    return 'Kategorie „$name“ löschen?';
  }

  @override
  String get contactCategoryMove => 'Verschieben';

  @override
  String get contactCategoriesHint =>
      'Am Griff ziehen, um zu ordnen. Die Reihenfolge gilt für den ganzen Haushalt.';

  @override
  String get inventorySearch => 'Inventar durchsuchen';

  @override
  String get inventoryEmptyTitle => 'Noch kein Inventar';

  @override
  String get inventoryEmptyBody =>
      'Hier steht, was der Haushalt besitzt, sobald jemand etwas eingetragen hat.';

  @override
  String get inventoryNothingFound => 'Nichts gefunden';

  @override
  String inventoryAttention(int count) {
    return 'Braucht Aufmerksamkeit ($count)';
  }

  @override
  String get inventoryAttentionNone => 'Nichts braucht Aufmerksamkeit';

  @override
  String get inventoryCategoryElectronics => 'Elektronik';

  @override
  String get inventoryCategoryVehicles => 'Fahrzeuge';

  @override
  String get inventoryCategoryHousehold => 'Haushalt';

  @override
  String get inventoryCategorySports => 'Sport';

  @override
  String get inventoryCategoryOther => 'Sonstiges';

  @override
  String get inventoryCategoryUnknown => 'Ohne bekannte Kategorie';

  @override
  String get inventoryStatusActive => 'Vorhanden';

  @override
  String get inventoryStatusSold => 'Verkauft';

  @override
  String get inventoryStatusDisposed => 'Entsorgt';

  @override
  String get inventoryStatusLost => 'Verloren';

  @override
  String get inventoryConditionNew => 'Neu';

  @override
  String get inventoryConditionGood => 'Gut';

  @override
  String get inventoryConditionFair => 'Ordentlich';

  @override
  String get inventoryConditionPoor => 'Abgenutzt';

  @override
  String get inventoryDueOverdue => 'überfällig';

  @override
  String inventoryDueLine(String label, String state) {
    return '$label $state';
  }

  @override
  String inventoryWarrantyUntil(String day) {
    return 'Garantie bis $day';
  }

  @override
  String inventoryWarrantyEnded(String day) {
    return 'Garantie abgelaufen am $day';
  }

  @override
  String get inventoryDatesTitle => 'Fristen';

  @override
  String get inventoryItemTitle => 'Gegenstand';

  @override
  String get inventoryPurchaseTitle => 'Kauf';

  @override
  String get inventoryNotesTitle => 'Notizen';

  @override
  String get inventoryLocation => 'Ort';

  @override
  String get inventoryBrand => 'Marke';

  @override
  String get inventoryModel => 'Modell';

  @override
  String get inventorySerial => 'Seriennummer';

  @override
  String get inventoryAccount => 'Konto';

  @override
  String get inventoryCondition => 'Zustand';

  @override
  String get inventoryStatus => 'Status';

  @override
  String get inventoryOdometer => 'Zählerstand';

  @override
  String inventoryOdometerOn(String reading, String day) {
    return '$reading (am $day)';
  }

  @override
  String get inventoryPurchaseDate => 'Gekauft am';

  @override
  String get inventoryPrice => 'Preis';

  @override
  String get inventoryVendor => 'Händler';

  @override
  String get inventoryWarranty => 'Garantie bis';

  @override
  String inventoryEveryMonths(int months) {
    String _temp0 = intl.Intl.pluralLogic(
      months,
      locale: localeName,
      other: 'alle $months Monate',
      one: 'jeden Monat',
    );
    return '$_temp0';
  }

  @override
  String get inventoryDone => 'Erledigt';

  @override
  String inventoryDoneTitle(String label) {
    return '$label: erledigt';
  }

  @override
  String get inventoryDoneOn => 'Erledigt am';

  @override
  String inventoryDoneOdometer(String unit) {
    return 'Zählerstand ($unit)';
  }

  @override
  String get inventoryDoneVendor => 'Werkstatt oder Händler';

  @override
  String get inventoryDoneNote => 'Notiz';

  @override
  String get inventoryDoneSaved => 'Als erledigt eingetragen.';

  @override
  String get inventoryFaultOdometer =>
      'Der Zählerstand muss eine ganze Zahl sein.';

  @override
  String get inventoryFaultTooLong => 'Der Text ist zu lang.';

  @override
  String get inventoryFailReadOnly => 'Du darfst das Inventar nur lesen.';

  @override
  String get inventoryFailNoAccess =>
      'Du hast keinen Zugriff mehr auf das Inventar.';

  @override
  String get inventoryFailNotOwner =>
      'Du darfst nur eigene Gegenstände ändern.';

  @override
  String get inventoryFailItemGone => 'Den Gegenstand gibt es nicht mehr.';

  @override
  String get inventoryFailDateGone =>
      'Die Frist ist schon erledigt oder gelöscht. Das Inventar wird neu geladen.';

  @override
  String get inventoryFailOdometerTooLow =>
      'Der Zählerstand liegt unter dem zuletzt eingetragenen.';

  @override
  String get inventoryFailInvalid =>
      'Der Server nimmt die Eingaben so nicht an.';

  @override
  String get inventoryFailLocationGone =>
      'Den gewählten Ort gibt es nicht mehr. Wähle einen anderen.';

  @override
  String get inventoryFailNameTaken => 'Diesen Namen gibt es hier schon.';

  @override
  String get inventoryFailPlaceGone =>
      'Den Ort gibt es nicht mehr. Das Inventar wird neu geladen.';

  @override
  String get inventoryFailCategoryGone =>
      'Die Kategorie gibt es nicht mehr. Das Inventar wird neu geladen.';

  @override
  String get inventoryFailLogGone =>
      'Den Eintrag gibt es nicht mehr. Der Verlauf wird neu geladen.';

  @override
  String get inventoryReceiptsTitle => 'Belege';

  @override
  String get inventoryBookingsTitle => 'Verknüpfte Buchungen';

  @override
  String get inventoryHistoryTitle => 'Verlauf';

  @override
  String get inventoryHistoryTotal => 'Gesamtkosten';

  @override
  String get inventoryHistoryEmpty => 'Noch nichts eingetragen.';

  @override
  String get inventoryHistoryNotLoaded =>
      'Der Verlauf ist auf diesem Gerät noch nicht geladen.';

  @override
  String get inventoryLogAdd => 'Eintrag hinzufügen';

  @override
  String get inventoryLogNewTitle => 'Neuer Eintrag im Wartungsbuch';

  @override
  String get inventoryLogEditTitle => 'Eintrag ändern';

  @override
  String inventoryLogDeleteTitle(String label) {
    return 'Eintrag „$label“ löschen?';
  }

  @override
  String get inventoryLogDeleteBody =>
      'Der Eintrag verschwindet aus dem Wartungsbuch. Stammt der Zählerstand des Gegenstands von ihm, gilt danach der jüngste Zählerstand der übrigen Einträge.';

  @override
  String get inventoryRolePurchase => 'Kauf';

  @override
  String get inventoryRoleRefund => 'Rückerstattung';

  @override
  String get inventoryRoleInstalment => 'Ratenzahlung';

  @override
  String get inventoryRoleMaintenance => 'Reparatur/Wartung';

  @override
  String get inventoryRoleAccessory => 'Zubehör';

  @override
  String get inventoryFailNoDocuments =>
      'Du darfst Dokumente nicht lesen und kannst deshalb keine Belege anhängen.';

  @override
  String get inventoryFailDocumentGone =>
      'Das Dokument gibt es nicht mehr, oder du siehst es nicht mehr. Die Dokumente werden neu geladen.';

  @override
  String inventoryFailReceiptsFull(int count) {
    return 'Ein Gegenstand nimmt höchstens $count Belege.';
  }

  @override
  String get inventoryReceiptsHint =>
      'Rechnung, Garantiekarte oder Anleitung anhängen.';

  @override
  String get inventoryReceiptAdd => 'Beleg hinzufügen';

  @override
  String get inventoryReceiptExisting => 'Vorhandenes Dokument';

  @override
  String get inventoryReceiptUploadFile => 'Datei hochladen';

  @override
  String get inventoryReceiptDetach => 'Beleg lösen';

  @override
  String inventoryReceiptDetachTitle(String name) {
    return 'Beleg „$name“ lösen?';
  }

  @override
  String get inventoryReceiptDetachBody =>
      'Das Dokument bleibt unter „Dokumente“ erhalten.';

  @override
  String get inventoryReceiptDetachConfirm => 'Lösen';

  @override
  String get inventoryReceiptPickTitle => 'Dokument auswählen';

  @override
  String get inventoryReceiptPickSearch => 'Dokumente durchsuchen';

  @override
  String get inventoryReceiptPickNoMatch => 'Keine passenden Dokumente';

  @override
  String get inventoryReceiptPickEmpty =>
      'Es gibt kein Dokument, das sich noch anhängen lässt.';

  @override
  String get inventoryReceiptUploadTitle => 'Beleg hochladen';

  @override
  String inventoryReceiptName(String name) {
    return '$name - Beleg';
  }

  @override
  String get inventoryReceiptCategory => 'Dokumentkategorie';

  @override
  String inventoryReceiptUploadHint(String folder) {
    return 'Das Dokument liegt danach unter „Dokumente“ im Ordner „$folder“ und ist für die Familie sichtbar.';
  }

  @override
  String get inventoryReceiptFolder => 'Inventar';

  @override
  String inventoryReceiptFiledNotAttached(String reason) {
    return '$reason Das Dokument ist schon abgelegt und liegt unter „Dokumente“; „Anhängen“ versucht es noch einmal.';
  }

  @override
  String get inventoryReceiptAttach => 'Anhängen';

  @override
  String get inventoryCategoriesChanged =>
      'Die Kategorien haben sich inzwischen geändert. Sie werden neu geladen.';

  @override
  String get inventoryManagePlaces => 'Lagerorte verwalten';

  @override
  String get inventoryManageCategories => 'Kategorien verwalten';

  @override
  String get inventoryPlaces => 'Lagerorte';

  @override
  String get inventoryCategories => 'Kategorien';

  @override
  String get inventoryPlacesHint =>
      'Tippen, um umzubenennen oder zu löschen. Am Griff ziehen, um zu ordnen. Gegenstände eines gelöschten Orts bleiben erhalten.';

  @override
  String get inventoryCategoriesHint =>
      'Tippen, um umzubenennen oder zu löschen. Am Griff ziehen, um zu ordnen. Gegenstände einer gelöschten Kategorie fallen auf „Sonstiges“ zurück.';

  @override
  String get inventoryPlacesEmptyTitle => 'Noch keine Lagerorte';

  @override
  String get inventoryPlacesEmptyBody => 'Leg mit „Neuer Ort“ den ersten an.';

  @override
  String get inventoryPlaceNew => 'Neuer Ort';

  @override
  String inventoryPlaceInsideNew(String place) {
    return 'Neuer Ort in „$place“';
  }

  @override
  String inventoryPlaceAddInside(String place) {
    return 'Unterort in „$place“ hinzufügen';
  }

  @override
  String get inventoryPlaceEdit => 'Ort ändern';

  @override
  String inventoryPlaceDeleteTitle(String name) {
    return 'Ort „$name“ löschen?';
  }

  @override
  String get inventoryPlaceDeleteBodyInside =>
      'Gegenstände an diesem Ort bleiben erhalten, stehen danach aber ohne Ort da. Seine Unterorte werden zu eigenen Orten.';

  @override
  String get inventoryPlaceDeleteBody =>
      'Gegenstände an diesem Ort bleiben erhalten, stehen danach aber ohne Ort da.';

  @override
  String get inventoryCategoryDeleteBody =>
      'Gegenstände dieser Kategorie bleiben erhalten und fallen danach auf „Sonstiges“ zurück.';

  @override
  String get inventoryEmptyBodyWrite =>
      'Leg mit „Gegenstand hinzufügen“ den ersten an.';

  @override
  String get inventoryAdd => 'Gegenstand hinzufügen';

  @override
  String get inventoryNew => 'Neuer Gegenstand';

  @override
  String get inventoryEdit => 'Gegenstand bearbeiten';

  @override
  String get inventoryEditAction => 'Bearbeiten';

  @override
  String inventoryDeleteTitle(String name) {
    return '„$name“ löschen?';
  }

  @override
  String get inventoryDeleteBody =>
      'Fristen und Wartungsbuch des Gegenstands gehen mit. Verknüpfte Dokumente und Buchungen bleiben.';

  @override
  String get inventoryCreated => 'Gegenstand angelegt.';

  @override
  String get inventorySaved => 'Gegenstand gespeichert.';

  @override
  String get inventoryDeleted => 'Gegenstand gelöscht.';

  @override
  String get inventoryName => 'Name';

  @override
  String get inventoryPhoto => 'Foto';

  @override
  String get inventoryPhotoPick => 'Bild wählen';

  @override
  String get inventoryPhotoRemove => 'Foto entfernen';

  @override
  String get photoUnreadable => 'Das Bild ließ sich nicht lesen.';

  @override
  String get photoCropTitle => 'Bild zuschneiden';

  @override
  String get photoCropConfirm => 'Zuschneiden';

  @override
  String get photoCropZoom => 'Zoom';

  @override
  String get photoCropHint =>
      'Bild verschieben und vergrößern. Der Kreis zeigt, was vom Foto zu sehen ist.';

  @override
  String get inventoryCategory => 'Kategorie';

  @override
  String get inventoryNoLocation => 'Kein Ort';

  @override
  String get inventoryPurchaseDateField => 'Kaufdatum';

  @override
  String get inventoryPriceField => 'Kaufpreis';

  @override
  String inventoryPriceIn(String currency) {
    return 'Kaufpreis ($currency)';
  }

  @override
  String get inventoryWarrantyMonths => 'Garantie (Monate)';

  @override
  String get inventoryOdometerUnit => 'Einheit';

  @override
  String get inventoryOdometerReadOn => 'Abgelesen am';

  @override
  String get inventoryDayClear => 'Datum entfernen';

  @override
  String get inventoryDateAdd => 'Frist hinzufügen';

  @override
  String get inventoryDateNew => 'Neue Frist';

  @override
  String get inventoryDateEdit => 'Frist bearbeiten';

  @override
  String get inventoryDateRemove => 'Frist entfernen';

  @override
  String get inventoryDateLabel => 'Bezeichnung';

  @override
  String get inventoryDateDay => 'Datum';

  @override
  String get inventoryDateOffset => 'Erinnern (Tage vorher)';

  @override
  String get inventoryDateMonths => 'Wiederholen alle (Monate)';

  @override
  String inventoryDateDistance(String unit) {
    return 'Wiederholen nach Strecke ($unit)';
  }

  @override
  String get inventoryDateApply => 'Übernehmen';

  @override
  String inventoryDateOffsetLine(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days Tage vorher',
      one: '1 Tag vorher',
      zero: 'am Tag selbst',
    );
    return '$_temp0';
  }

  @override
  String inventoryDateDistanceLine(String distance, String unit) {
    return 'alle $distance $unit';
  }

  @override
  String get inventoryDatesFull =>
      'Mehr als zehn Fristen nimmt der Server nicht an.';

  @override
  String get inventoryFaultName => 'Der Name fehlt.';

  @override
  String get inventoryFaultPrice => 'Der Preis muss eine Zahl ab 0 sein.';

  @override
  String get inventoryFaultWarranty =>
      'Die Garantie muss zwischen 0 und 600 Monaten liegen.';

  @override
  String get inventoryFaultReading =>
      'Der Zählerstand muss eine ganze Zahl ab 0 sein.';

  @override
  String get inventoryFaultDateLabel => 'Die Bezeichnung fehlt.';

  @override
  String get inventoryFaultDateDay => 'Das Datum fehlt.';

  @override
  String get inventoryFaultDateOffset => 'Zwischen 0 und 365 Tagen.';

  @override
  String get inventoryFaultDateMonths => 'Zwischen 1 und 600 Monaten.';

  @override
  String get inventoryFaultDateDistance => 'Eine ganze Zahl über 0.';

  @override
  String get documentsSearch => 'Dokumente durchsuchen';

  @override
  String get documentsEmptyTitle => 'Noch keine Dokumente';

  @override
  String get documentUpload => 'Hochladen';

  @override
  String get documentPickFile => 'Datei wählen';

  @override
  String get documentTakePhoto => 'Foto aufnehmen';

  @override
  String get documentsArchive => 'Archiv';

  @override
  String get documentsArchiveEmpty => 'Nichts archiviert';

  @override
  String documentPhotoName(String day) {
    return 'Foto vom $day';
  }

  @override
  String get documentNew => 'Neues Dokument';

  @override
  String get documentEdit => 'Dokument ändern';

  @override
  String get documentName => 'Name';

  @override
  String get documentNameMissing => 'Der Name fehlt.';

  @override
  String get documentNameTooLong =>
      'Der Name darf höchstens 200 Zeichen haben.';

  @override
  String get documentCategory => 'Kategorie';

  @override
  String get documentSubjectNone => 'Niemand';

  @override
  String get documentNobodyChosen => 'Wähle mindestens ein Mitglied.';

  @override
  String get documentExpiryNone => 'Kein Ablaufdatum';

  @override
  String get documentExpiryClear => 'Ablaufdatum entfernen';

  @override
  String get documentReminder => 'Erinnern';

  @override
  String get documentReminderNone => 'Nicht erinnern';

  @override
  String get documentReminderOnDay => 'Am Tag des Ablaufs';

  @override
  String documentReminderDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days Tage vorher',
      one: '1 Tag vorher',
    );
    return '$_temp0';
  }

  @override
  String get documentArchive => 'Archivieren';

  @override
  String get documentRestore => 'Wiederherstellen';

  @override
  String get documentArchived => 'Archiviert';

  @override
  String get documentArchivedBody => 'Dieses Dokument steht nur im Archiv.';

  @override
  String get documentDeleteTitle => 'Dokument löschen?';

  @override
  String get documentDeleteBody =>
      'Die Datei wird auf dem Server und auf diesem Gerät gelöscht. Das lässt sich nicht rückgängig machen.';

  @override
  String get documentFailNotOwner =>
      'Nur wer das Dokument hochgeladen hat, kann es ändern.';

  @override
  String get documentFailFolderMissing =>
      'Diesen Ordner gibt es nicht mehr. Wähle einen anderen.';

  @override
  String get documentSourceNoApp => 'Auf diesem Gerät gibt es dafür keine App.';

  @override
  String get documentSourceTooLarge => 'Die Datei ist zu groß für die App.';

  @override
  String get documentSourceUnreadable => 'Die Datei ließ sich nicht lesen.';

  @override
  String get documentsNothingFound => 'Nichts gefunden';

  @override
  String documentsExpiring(int count) {
    return 'Läuft bald ab ($count)';
  }

  @override
  String get documentsExpiringNone => 'Nichts läuft bald ab';

  @override
  String get documentsNoFolder => 'Ohne Ordner';

  @override
  String get documentCategoryMedical => 'Gesundheit';

  @override
  String get documentCategorySchool => 'Schule';

  @override
  String get documentCategoryIdentity => 'Ausweise';

  @override
  String get documentCategoryInsurance => 'Versicherung';

  @override
  String get documentCategoryFinance => 'Finanzen';

  @override
  String get documentCategoryHome => 'Zuhause';

  @override
  String get documentCategoryVehicle => 'Fahrzeug';

  @override
  String get documentCategoryLegal => 'Recht';

  @override
  String get documentCategoryTravel => 'Reisen';

  @override
  String get documentCategoryPets => 'Haustiere';

  @override
  String get documentCategoryWarranty => 'Garantie';

  @override
  String get documentCategoryTaxes => 'Steuern';

  @override
  String get documentCategoryWork => 'Arbeit';

  @override
  String get documentCategoryOther => 'Sonstiges';

  @override
  String documentExpired(String day) {
    return 'abgelaufen am $day';
  }

  @override
  String get documentExpiresToday => 'läuft heute ab';

  @override
  String get documentExpiresTomorrow => 'läuft morgen ab';

  @override
  String documentExpiresInDays(int days) {
    return 'läuft ab in $days Tagen';
  }

  @override
  String get documentOnDevice => 'Auf dem Gerät';

  @override
  String get documentOnDeviceBody =>
      'Die Datei liegt auf diesem Gerät und öffnet sich auch ohne Netz.';

  @override
  String get documentOpen => 'Öffnen';

  @override
  String get documentLoading => 'Wird geladen …';

  @override
  String get documentRemoveFile => 'Vom Gerät entfernen';

  @override
  String get documentFileRemoved => 'Vom Gerät entfernt.';

  @override
  String get documentFile => 'Datei';

  @override
  String documentFileLine(String name, String size) {
    return '$name · $size';
  }

  @override
  String get documentFolder => 'Ordner';

  @override
  String get documentSubject => 'Person';

  @override
  String get documentVisibility => 'Sichtbar für';

  @override
  String get documentVisibilityFamily => 'Haushalt';

  @override
  String get documentVisibilityRestricted => 'Ausgewählte Mitglieder';

  @override
  String get documentVisibilityPrivate => 'Nur für mich';

  @override
  String get documentExpires => 'Läuft ab am';

  @override
  String get documentDescription => 'Beschreibung';

  @override
  String get documentUploaded => 'Hochgeladen';

  @override
  String documentUploadedBy(String name, String day) {
    return '$name, $day';
  }

  @override
  String get documentFailOffline =>
      'Zum Laden der Datei braucht es eine Verbindung.';

  @override
  String get documentFailNoAccess =>
      'Du hast keinen Zugriff mehr auf die Dokumente.';

  @override
  String get documentFailGone => 'Das Dokument gibt es nicht mehr.';

  @override
  String get documentFailStorageDown =>
      'Der Server kann die Datei gerade nicht holen.';

  @override
  String get documentFailNoSpace =>
      'Die Datei konnte nicht auf dem Gerät abgelegt werden.';

  @override
  String get documentFailRefused => 'Der Server hat das Laden abgelehnt.';

  @override
  String get documentNoApp =>
      'Auf diesem Gerät kann nichts diesen Dateityp anzeigen.';

  @override
  String get documentOpenFailed => 'Die Datei ließ sich nicht öffnen.';

  @override
  String get healthTabMedications => 'Medikamente';

  @override
  String get healthTabVitals => 'Werte';

  @override
  String get healthPrnTitle => 'Nach Bedarf';

  @override
  String get healthAllMedsTitle => 'Alle Medikamente';

  @override
  String get healthNothingToday => 'Heute ist nichts zu nehmen.';

  @override
  String get healthNoMedsTitle => 'Keine Medikamente';

  @override
  String get healthNoMedsBody =>
      'Hier stehen Medikamente mit ihrem Einnahmeplan.';

  @override
  String get healthDoseOpen => 'offen';

  @override
  String get healthDoseOverdue => 'überfällig';

  @override
  String get healthDoseTaken => 'genommen';

  @override
  String healthDoseTakenAt(String time) {
    return 'genommen um $time';
  }

  @override
  String get healthDoseSkipped => 'ausgelassen';

  @override
  String get healthTake => 'Genommen';

  @override
  String get healthSkip => 'Auslassen';

  @override
  String get healthUndo => 'Zurücksetzen';

  @override
  String get healthTakeNow => 'Jetzt genommen';

  @override
  String healthQty(String qty) {
    return '$qty×';
  }

  @override
  String healthPrnLast(String time) {
    return 'Heute zuletzt um $time';
  }

  @override
  String get healthPrnNone => 'Heute noch nicht genommen';

  @override
  String healthPrnNext(String time) {
    return 'Frühestens wieder: $time';
  }

  @override
  String healthPlanDaily(String times) {
    return 'täglich $times';
  }

  @override
  String healthPlanDays(String days, String times) {
    return '$days $times';
  }

  @override
  String healthStock(String amount) {
    return 'Vorrat: $amount';
  }

  @override
  String get healthStockLow => 'Vorrat geht zur Neige';

  @override
  String get healthNoVitalsTitle => 'Noch keine Werte';

  @override
  String get healthNoVitalsBody =>
      'Hier stehen die Messungen der letzten 90 Tage.';

  @override
  String get healthAddVital => 'Wert erfassen';

  @override
  String get healthVitalBp => 'Blutdruck';

  @override
  String get healthVitalWeight => 'Gewicht';

  @override
  String get healthVitalTemp => 'Temperatur';

  @override
  String get healthVitalGlucose => 'Blutzucker';

  @override
  String get healthVitalSpo2 => 'Sauerstoffsättigung';

  @override
  String get healthVitalHeight => 'Größe';

  @override
  String get healthVitalHead => 'Kopfumfang';

  @override
  String get healthVitalSleep => 'Schlaf';

  @override
  String get healthVitalMood => 'Stimmung';

  @override
  String healthPulse(String value) {
    return 'Puls $value';
  }

  @override
  String healthVitalValue(String unit) {
    return 'Wert ($unit)';
  }

  @override
  String get healthVitalSystolic => 'Oberer Wert (mmHg)';

  @override
  String get healthVitalDiastolic => 'Unterer Wert (mmHg)';

  @override
  String get healthVitalPulse => 'Puls (wenn gemessen)';

  @override
  String get healthVitalWhen => 'Gemessen';

  @override
  String get healthVitalNote => 'Notiz';

  @override
  String get healthVitalSaved => 'Wert gespeichert.';

  @override
  String get healthVitalDeleteTitle => 'Messung löschen?';

  @override
  String get healthVitalDelete => 'Messung löschen';

  @override
  String get healthFaultMissing => 'Bitte einen Wert eintragen.';

  @override
  String get healthFaultNumber => 'Das ist keine Zahl.';

  @override
  String get healthFaultRange => 'Dieser Wert ist nicht möglich.';

  @override
  String get healthFaultBpOrder =>
      'Der obere Wert muss über dem unteren liegen.';

  @override
  String get healthFailReadOnly => 'Du darfst die Gesundheit nur lesen.';

  @override
  String get healthFailNoAccess =>
      'Du hast keinen Zugriff mehr auf die Gesundheit.';

  @override
  String get healthFailNotYours =>
      'Für diese Person darfst du nichts eintragen.';

  @override
  String get healthFailGone =>
      'Das gibt es nicht mehr. Die Gesundheit wird neu geladen.';

  @override
  String get healthFailInvalidUnit =>
      'Der Server nimmt diese Einheit nicht an.';

  @override
  String get moneyTitle => 'Taschengeld';

  @override
  String get moneyBalanceLabel => 'Dein Taschengeld';

  @override
  String moneyPlanWeekly(String amount) {
    return '$amount jede Woche';
  }

  @override
  String moneyPlanMonthly(String amount) {
    return '$amount jeden Monat';
  }

  @override
  String moneyPlanNext(String day) {
    return 'nächste Gutschrift am $day';
  }

  @override
  String get moneyPlanPaused => 'pausiert';

  @override
  String get moneyWithdrawal => 'Auszahlen';

  @override
  String get moneyDeposit => 'Einzahlen';

  @override
  String get moneyNoAccountTitle => 'Kein Taschengeld-Konto';

  @override
  String get moneyNoAccountBody =>
      'Für dieses Konto führt der Haushalt kein Taschengeld. Konten verwaltet ein Admin unter „Taschengeld verwalten“.';

  @override
  String get moneyReadOnlyNotice =>
      'Dieses Konto darf die Belohnungen nur lesen. Anfragen und Zurückziehen sind hier nicht möglich.';

  @override
  String get moneyOpenRequestsTitle => 'Offene Anfragen';

  @override
  String moneyDecidedRequestsTitle(int count) {
    return 'Entschiedene Anfragen ($count)';
  }

  @override
  String moneyRequestLine(String kind, String amount) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'withdrawal': 'Auszahlung',
      'other': 'Einzahlung',
    });
    return '$_temp0 · $amount';
  }

  @override
  String moneyRequestState(String state) {
    String _temp0 = intl.Intl.selectLogic(state, {
      'open': 'offen',
      'accepted': 'angenommen',
      'rejected': 'abgelehnt',
      'withdrawn': 'zurückgezogen',
      'other': 'Stand unbekannt',
    });
    return '$_temp0';
  }

  @override
  String get moneyCancelled => 'Anfrage zurückgezogen.';

  @override
  String get moneyHistoryTitle => 'Verlauf';

  @override
  String get moneyHistoryEmpty => 'Noch keine Buchungen';

  @override
  String moneyEntryKind(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'allowance': 'Taschengeld',
      'credit': 'Gutschrift',
      'adjustment': 'Korrektur',
      'withdrawal': 'Auszahlung',
      'deposit': 'Einzahlung',
      'other': 'Buchung',
    });
    return '$_temp0';
  }

  @override
  String moneySheetTitle(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'withdrawal': 'Auszahlung anfragen',
      'other': 'Einzahlung anfragen',
    });
    return '$_temp0';
  }

  @override
  String get moneySheetBalance => 'Kontostand';

  @override
  String get moneyAmountLabel => 'Betrag';

  @override
  String get moneyAmountTooMuch => 'So viel ist nicht auf dem Konto.';

  @override
  String get moneySheetHint =>
      'Ein Admin muss zustimmen. Erst dann wird gebucht.';

  @override
  String get moneySheetSend => 'Anfragen';

  @override
  String get moneyRequested =>
      'Anfrage gestellt. Ein Admin muss noch zustimmen.';

  @override
  String get moneyRequestUnanswered =>
      'Es ist ungewiss, ob die Anfrage angekommen ist. Du kannst es erneut versuchen: Sie wird höchstens einmal gestellt.';

  @override
  String moneyFailure(String failure) {
    String _temp0 = intl.Intl.selectLogic(failure, {
      'offline': 'Dafür ist eine Verbindung nötig. Es wurde nichts geändert.',
      'unanswered': 'Der Server hat nicht geantwortet. Ob es angekommen ist, ist ungewiss.',
      'temporary':
          'Der Server kann gerade nicht. Versuch es gleich noch einmal.',
      'signedOut': 'Die Anmeldung dieses Geräts wurde beendet.',
      'readOnly': 'Dieses Konto darf die Belohnungen nur lesen.',
      'noAccess': 'Dieses Konto hat keinen Zugriff mehr auf die Belohnungen.',
      'insufficientFunds': 'Das Guthaben reicht dafür nicht.',
      'noAccount': 'Für dich gibt es kein Taschengeld-Konto mehr.',
      'invalid': 'Der Betrag wurde nicht angenommen.',
      'alreadyDecided': 'Die Anfrage wurde inzwischen entschieden.',
      'gone': 'Diese Anfrage gibt es nicht mehr.',
      'undoExpired': 'Rückgängig geht nur in den ersten 10 Minuten.',
      'other': 'Die Anfrage wurde nicht angenommen.',
    });
    return '$_temp0';
  }

  @override
  String get wasteRemindersTitle => 'Erinnerungen';

  @override
  String get reminderSettingOff => 'Aus';

  @override
  String wasteReminderDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days Tage vorher',
      one: 'Am Vortag',
      zero: 'Am Tag der Abholung',
    );
    return '$_temp0';
  }

  @override
  String wasteReminderLine(String when, String time) {
    return '$when um $time';
  }

  @override
  String wasteReminderSheetTitle(String name) {
    return 'Erinnerung an „$name“';
  }

  @override
  String get wasteReminderSwitch => 'An die Abholung erinnern';

  @override
  String get wasteReminderWhen => 'Wann';

  @override
  String get wasteReminderTime => 'Uhrzeit';

  @override
  String get shiftLeadTitle => 'Erinnerung vor einer Schicht';

  @override
  String get shiftLeadAtStart => 'Zum Beginn der Schicht';

  @override
  String shiftLeadMinutes(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes Minuten vorher',
      one: '1 Minute vorher',
    );
    return '$_temp0';
  }

  @override
  String shiftLeadHours(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours Stunden vorher',
      one: '1 Stunde vorher',
    );
    return '$_temp0';
  }

  @override
  String settingFailure(String failure) {
    String _temp0 = intl.Intl.selectLogic(failure, {
      'offline': 'Dafür ist eine Verbindung nötig. Es wurde nichts geändert.',
      'unanswered': 'Der Server hat nicht geantwortet. Ob es angekommen ist, ist ungewiss.',
      'temporary':
          'Der Server kann gerade nicht. Versuch es gleich noch einmal.',
      'signedOut': 'Die Anmeldung dieses Geräts wurde beendet.',
      'readOnly': 'Dieses Konto darf hier nur lesen.',
      'noAccess': 'Dieses Konto hat hier keinen Zugriff mehr.',
      'gone': 'Diese Abfallart gibt es nicht mehr.',
      'other': 'Die Einstellung wurde nicht angenommen.',
    });
    return '$_temp0';
  }

  @override
  String todayWidgetShift(String name) {
    return 'Schicht: $name';
  }

  @override
  String todayWidgetPickupToday(String names) {
    return 'Abholung heute: $names';
  }

  @override
  String todayWidgetPickupTomorrow(String names) {
    return 'Abholung morgen: $names';
  }

  @override
  String todayWidgetShopping(String open) {
    return 'Einkauf: $open';
  }

  @override
  String todayWidgetMore(int count) {
    return '+ $count weitere';
  }

  @override
  String get shareTitle => 'Teilen';

  @override
  String get shareTextLabel => 'Text';

  @override
  String get shareTargetLabel => 'Ablegen als';

  @override
  String get shareTargetShopping => 'Einkauf';

  @override
  String get shareTargetTask => 'Aufgabe';

  @override
  String get shareTargetNote => 'Notiz';

  @override
  String get shareListLabel => 'Liste';

  @override
  String sharePreviewItem(String name) {
    return 'Wird der Artikel „$name“.';
  }

  @override
  String get sharePreviewItemLink => 'Der Link wird am Artikel hinterlegt.';

  @override
  String get sharePreviewItemNotes =>
      'Der ganze Text steht in der Notiz des Artikels.';

  @override
  String sharePreviewTask(String title) {
    return 'Wird die Aufgabe „$title“.';
  }

  @override
  String get sharePreviewTaskMore =>
      'Der ganze Text steht in der Beschreibung.';

  @override
  String get sharePreviewNote => 'Wird eine Notiz mit dem ganzen Text.';

  @override
  String sharePreviewNoteTitled(String title) {
    return 'Wird die Notiz „$title“ mit dem ganzen Text.';
  }

  @override
  String shareCut(int count) {
    return 'Der Text ist zu lang und wird nach $count Zeichen gekürzt.';
  }

  @override
  String get shareNoTargets =>
      'Mit diesem Konto lässt sich Text nirgends ablegen.';

  @override
  String shareSavedItem(String list) {
    return 'Auf „$list“ gesetzt';
  }

  @override
  String get shareSavedTask => 'Aufgabe angelegt';

  @override
  String get shareSavedNote => 'Notiz angelegt';

  @override
  String get shareSavedDocument => 'Dokument hochgeladen';

  @override
  String get shareFileNameLabel => 'Name des Dokuments';

  @override
  String get shareUpload => 'Hochladen';

  @override
  String get shareUploadHint =>
      'Die Datei wird als Dokument des Haushalts hochgeladen. Ordner, Kategorie und wer es sieht, stellst du danach am Dokument unter „Dokument ändern“ ein.';

  @override
  String get shareFileNoRight =>
      'Mit diesem Konto lassen sich keine Dokumente hochladen.';

  @override
  String get shareFileTooLargeForApp =>
      'Die Datei ist zu groß, um sie an axTop Family zu teilen.';

  @override
  String get shareUnnamedFile => 'Geteilte Datei';

  @override
  String get uploadFailOffline => 'Zum Hochladen braucht es eine Verbindung.';

  @override
  String get uploadFailUnanswered =>
      'Es kam keine Antwort. Versuch es noch einmal; doppelt entsteht das Dokument dabei nicht.';

  @override
  String uploadFailTooLarge(String size) {
    return 'Die Datei ist zu groß. Der Server nimmt höchstens $size.';
  }

  @override
  String get uploadFailTooLargeUnknown =>
      'Die Datei ist zu groß für den Server.';

  @override
  String get uploadFailType => 'Der Server nimmt diese Art von Datei nicht an.';

  @override
  String get uploadFailEmpty => 'Die Datei ist leer.';

  @override
  String get uploadFailUnreadable => 'Die Datei lässt sich nicht mehr lesen.';

  @override
  String get uploadFailReadOnly => 'Du darfst Dokumente nur lesen.';

  @override
  String get uploadFailInvalid => 'Der Server nimmt die Angaben so nicht an.';

  @override
  String get uploadFailRefused => 'Der Server hat das Hochladen abgelehnt.';

  @override
  String get documentsFolders => 'Ordner';

  @override
  String get folderNew => 'Neuer Ordner';

  @override
  String get folderEdit => 'Ordner ändern';

  @override
  String get foldersEmptyTitle => 'Noch keine Ordner';

  @override
  String folderDocuments(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Dokumente',
      one: '1 Dokument',
      zero: 'Keine Dokumente',
    );
    return '$_temp0';
  }

  @override
  String get folderName => 'Name';

  @override
  String get folderNameMissing => 'Der Name fehlt.';

  @override
  String get folderLiesIn => 'Liegt in';

  @override
  String get folderTop => 'Oberste Ebene';

  @override
  String get folderFailNameTaken =>
      'Dort gibt es schon einen Ordner mit diesem Namen.';

  @override
  String get folderFailTooDeep =>
      'Ordner lassen sich höchstens fünf Ebenen tief schachteln.';

  @override
  String get folderFailGone => 'Den Ordner gibt es nicht mehr.';

  @override
  String get folderFailContentChanged =>
      'Der Inhalt des Ordners hat sich geändert. Es wurde nichts gelöscht. Versuch es noch einmal.';

  @override
  String get folderFailNotManageable =>
      'Es wurde nichts gelöscht. In diesem Ordner liegen inzwischen Dokumente, die du nicht löschen darfst.';

  @override
  String get folderFailBusy =>
      'Dieser Ordner wird gerade gelöscht. Versuch es danach noch einmal.';

  @override
  String folderFailPartial(int deleted, int failed) {
    return 'Dokumente gelöscht: $deleted. Nicht gelöscht: $failed. Der Ordner blieb erhalten.';
  }

  @override
  String folderDeleteTitle(String name) {
    return 'Ordner „$name“ löschen?';
  }

  @override
  String folderDeleteSubfolders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Unterordner werden mit gelöscht.',
      one: 'Ein Unterordner wird mit gelöscht.',
    );
    return '$_temp0';
  }

  @override
  String folderDeleteDocuments(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Im Ordner liegen $count Dokumente.',
      one: 'Im Ordner liegt ein Dokument.',
    );
    return '$_temp0';
  }

  @override
  String get folderDeleteLinked =>
      'Wenn du die Dokumente mit löschst, betrifft das Einträge in anderen Bereichen:';

  @override
  String get folderDeleteNotAllowed =>
      'Du darfst nicht alle Dokumente in diesem Ordner löschen.';

  @override
  String get folderDeleteKeep => 'Nur Ordner löschen, Dokumente behalten';

  @override
  String get folderDeleteAll => 'Ordner und Dokumente löschen';

  @override
  String get moduleSplitExpenses => 'Geteilte Ausgaben';

  @override
  String get documentsSort => 'Sortieren';

  @override
  String documentsSortKind(String sort) {
    String _temp0 = intl.Intl.selectLogic(sort, {
      'updated': 'Zuletzt geändert',
      'size': 'Größe',
      'expiring': 'Ablauf',
      'other': 'Name',
    });
    return '$_temp0';
  }

  @override
  String get documentsSortAscending => 'Aufsteigend';

  @override
  String get documentsSortDescending => 'Absteigend';

  @override
  String get documentsFilterAll => 'Alle';

  @override
  String get documentsSelect => 'Auswählen';

  @override
  String documentsSelected(int count) {
    return '$count ausgewählt';
  }

  @override
  String get documentsSelectAll => 'Alle auswählen';

  @override
  String get documentsSelectNone => 'Keine auswählen';

  @override
  String get documentsSelectDone => 'Auswahl beenden';

  @override
  String get documentsMove => 'Verschieben';

  @override
  String get documentsMoveTitle => 'Verschieben nach';

  @override
  String documentsDeleteTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Dokumente löschen?',
      one: '1 Dokument löschen?',
    );
    return '$_temp0';
  }

  @override
  String get documentsDeleteBody =>
      'Die Dateien werden auf dem Server und auf diesem Gerät gelöscht. Das lässt sich nicht rückgängig machen.';

  @override
  String documentsBulkDone(int count, String action) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Dokumente',
      one: '1 Dokument',
    );
    String _temp1 = intl.Intl.selectLogic(action, {
      'move': 'verschoben',
      'archive': 'archiviert',
      'restore': 'wiederhergestellt',
      'other': 'gelöscht',
    });
    return '$_temp0 $_temp1.';
  }

  @override
  String documentsBulkPartial(int done, int total, String action) {
    String _temp0 = intl.Intl.selectLogic(action, {
      'move': 'verschoben',
      'archive': 'archiviert',
      'restore': 'wiederhergestellt',
      'other': 'gelöscht',
    });
    return '$done von $total $_temp0.';
  }

  @override
  String documentsUploaded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Dokumente',
      one: '1 Dokument',
    );
    return '$_temp0 hochgeladen.';
  }

  @override
  String documentFilesTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Dateien',
      one: '1 Datei',
    );
    return '$_temp0';
  }

  @override
  String get documentFilesNames => 'Jedes Dokument heißt wie seine Datei.';

  @override
  String documentFilesProgress(int current, int total) {
    return 'Datei $current von $total …';
  }

  @override
  String documentFilesPartial(int done, int total) {
    return '$done von $total hochgeladen. Was übrig ist, steht unten mit dem Grund.';
  }

  @override
  String documentFilesLeftOut(int count, int max) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Dateien wurden nicht übernommen',
      one: 'Eine Datei wurde nicht übernommen',
    );
    return '$_temp0: Es gehen höchstens $max auf einmal.';
  }

  @override
  String documentFilesSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Dateien fehlen',
      one: 'Eine Datei fehlt',
    );
    return '$_temp0: zu groß für die App oder nicht lesbar.';
  }

  @override
  String get documentPickFolder => 'Ordner wählen';

  @override
  String folderUploadTitle(String name) {
    return 'Ordner „$name“';
  }

  @override
  String folderUploadCountFolders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count neue Ordner',
      one: '1 neuer Ordner',
    );
    return '$_temp0';
  }

  @override
  String folderUploadCountSkipped(int count) {
    return '$count übersprungen';
  }

  @override
  String folderUploadCountRejected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count gehen nicht',
      one: '1 geht nicht',
    );
    return '$_temp0';
  }

  @override
  String get folderUploadWillCreate => 'Wird angelegt';

  @override
  String get folderUploadWillMerge => 'Gibt es schon, wird mitbenutzt';

  @override
  String get folderUploadWillUpload => 'Wird hochgeladen';

  @override
  String get folderUploadWillSkip => 'Gibt es dort schon, wird übersprungen';

  @override
  String get folderUploadIsDone => 'Hochgeladen';

  @override
  String folderUploadReject(String reason) {
    String _temp0 = intl.Intl.selectLogic(reason, {
      'unsafePath':
          'Der Pfad enthält einen Abschnitt, den die App nicht übernimmt.',
      'nameTooLong': 'Ein Datei- oder Ordnername ist zu lang.',
      'tooDeep': 'Liegt tiefer als fünf Ordnerebenen.',
      'empty': 'Die Datei ist leer.',
      'type': 'Diese Art von Datei nimmt der Server nicht.',
      'tooLarge': 'Die Datei ist zu groß.',
      'other': 'Geht nicht.',
    });
    return '$_temp0';
  }

  @override
  String get folderUploadParentFailed =>
      'Der Ordner darüber wurde nicht angelegt.';

  @override
  String get folderUploadExistingFolders => 'Vorhandene Ordner';

  @override
  String get folderUploadMerge => 'Mitbenutzen';

  @override
  String folderUploadMergeOff(String name) {
    return 'Daneben neu: $name';
  }

  @override
  String get folderUploadSkipExisting => 'Vorhandene Dateien überspringen';

  @override
  String folderUploadSkipExistingHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Dateien gibt es am Ziel schon.',
      one: 'Eine Datei gibt es am Ziel schon.',
    );
    return '$_temp0 Ausgeschaltet kommen sie mit Datum und Uhrzeit im Namen dazu.';
  }

  @override
  String folderUploadRejectedTitle(int count) {
    return 'Gehen nicht ($count)';
  }

  @override
  String folderUploadMore(int max) {
    return 'Der Ordner enthält mehr als $max Dateien. Die übrigen fehlen hier.';
  }

  @override
  String folderUploadHint(String size) {
    return 'Jede Datei darf höchstens $size groß sein. Leere Ordner werden nicht angelegt.';
  }

  @override
  String get folderUploadHintNoLimit => 'Leere Ordner werden nicht angelegt.';

  @override
  String get folderUploadNothing =>
      'In diesem Ordner liegt nichts, was hochgeladen werden kann.';

  @override
  String get folderUploadEmpty => 'In diesem Ordner liegen keine Dateien.';

  @override
  String folderUploadProgress(int current, int total) {
    return '$current von $total …';
  }

  @override
  String get folderUploadCancelled => 'Abgebrochen.';

  @override
  String get folderUploadReplan =>
      'Ein Ordner wurde inzwischen gelöscht. Die Vorschau zeigt den neuen Stand.';

  @override
  String get folderUploadFoldersOnly => 'Ordner angelegt.';

  @override
  String folderUploadPartial(int done, int total) {
    return '$done von $total hochgeladen.';
  }

  @override
  String get contactShare => 'Teilen';

  @override
  String get contactToPhone => 'In Telefonkontakte übernehmen';

  @override
  String get contactCardFailed => 'Die vCard ließ sich nicht erstellen.';

  @override
  String get contactsImport => 'vCard einlesen';

  @override
  String get contactImportTitle => 'Kontakte einlesen';

  @override
  String get contactImportIntro =>
      'Wähle, welche Kontakte aus der Datei angelegt werden.';

  @override
  String get contactImportSelectAll => 'Alle auswählen';

  @override
  String get contactImportDeselectAll => 'Alle abwählen';

  @override
  String get contactImportExists => 'schon vorhanden';

  @override
  String get contactImportFitted => 'gekürzt';

  @override
  String get contactImportFiled => 'angelegt';

  @override
  String contactImportNameless(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Karten ohne Namen sind ausgelassen.',
      one: '1 Karte ohne Namen ist ausgelassen.',
    );
    return '$_temp0';
  }

  @override
  String contactImportMore(int max) {
    return 'In der Datei stehen mehr als $max Kontakte. Die übrigen sind ausgelassen.';
  }

  @override
  String get contactImportNone => 'In der Datei steht kein Kontakt mit Namen.';

  @override
  String contactImportSubmit(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Kontakte anlegen',
      one: '1 Kontakt anlegen',
      zero: 'Kontakte anlegen',
    );
    return '$_temp0';
  }

  @override
  String contactImportProgress(int current, int total) {
    return '$current von $total …';
  }

  @override
  String contactImportedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Kontakte angelegt.',
      one: '1 Kontakt angelegt.',
    );
    return '$_temp0';
  }

  @override
  String contactImportPartial(int done, int total) {
    return '$done von $total angelegt.';
  }

  @override
  String get contactImportNoRight =>
      'Mit diesem Konto lassen sich keine Kontakte anlegen.';

  @override
  String get healthMedAdd => 'Medikament hinzufügen';

  @override
  String get healthMedNew => 'Neues Medikament';

  @override
  String get healthMedEdit => 'Medikament ändern';

  @override
  String get healthMedName => 'Name';

  @override
  String get healthMedDosage => 'Dosis';

  @override
  String get healthMedDosageHint => 'zum Beispiel 400 mg';

  @override
  String get healthMedForm => 'Form';

  @override
  String get healthMedFormHint => 'zum Beispiel Tablette';

  @override
  String get healthMedActive => 'Aktiv';

  @override
  String get healthMedInactive => 'Inaktiv';

  @override
  String get healthMedInterval => 'Mindestabstand (Stunden)';

  @override
  String get healthMedPrnDose => 'Menge je Einnahme';

  @override
  String get healthMedPrnDoseHint => 'Geht bei jeder Einnahme vom Vorrat ab.';

  @override
  String get healthMedPlan => 'Einnahmeplan';

  @override
  String get healthMedPlanAdd => 'Zeit hinzufügen';

  @override
  String get healthMedPlanNone => 'Noch keine Zeiten.';

  @override
  String get healthMedPlanRemove => 'Zeit entfernen';

  @override
  String healthMedPlanFrom(String day) {
    return 'ab $day';
  }

  @override
  String healthMedPlanUntil(String day) {
    return 'bis $day';
  }

  @override
  String get healthMedPlanOff => 'ausgeschaltet';

  @override
  String get healthScheduleTitle => 'Zeit des Plans';

  @override
  String get healthScheduleTime => 'Uhrzeit';

  @override
  String get healthScheduleDays => 'Wochentage';

  @override
  String get healthScheduleDaysHint => 'Ohne Auswahl gilt die Zeit täglich.';

  @override
  String get healthScheduleDose => 'Menge';

  @override
  String get healthScheduleDaily => 'täglich';

  @override
  String get healthMedVisibility => 'Sichtbarkeit';

  @override
  String get healthVisibilityPrivate => 'Privat';

  @override
  String get healthVisibilityFamily => 'Familie';

  @override
  String get healthVisibilityAuto => 'Voreinstellung';

  @override
  String get healthMedStock => 'Vorrat';

  @override
  String get healthMedStockUnit => 'Einheit';

  @override
  String get healthMedThreshold => 'Nachkaufen ab';

  @override
  String get healthMedPerson => 'Für';

  @override
  String get healthMedPersonMe => 'Mich';

  @override
  String healthMedOwner(String name) {
    return 'Für $name';
  }

  @override
  String get healthMedDeleteTitle => 'Medikament löschen?';

  @override
  String get healthMedDeleteBody =>
      'Einnahmeplan und Verlauf werden mitgelöscht.';

  @override
  String get healthMedSaved => 'Medikament gespeichert.';

  @override
  String get healthMedDeleted => 'Medikament gelöscht.';

  @override
  String get healthMedGone => 'Dieses Medikament gibt es nicht mehr.';

  @override
  String get healthFaultNameMissing => 'Name fehlt.';

  @override
  String get healthFaultNegative => 'Nicht weniger als null.';

  @override
  String get healthFaultInterval =>
      'Mehr als 0 und höchstens 672 Stunden (28 Tage).';

  @override
  String get healthFaultTooManyTimes => 'Höchstens 48 Zeiten.';

  @override
  String get healthLogTitle => 'Einnahmeprotokoll';

  @override
  String get healthLogEmpty => 'Noch keine Einträge.';

  @override
  String get healthLogMore => 'Mehr anzeigen';

  @override
  String get healthLogPending => 'steht aus';

  @override
  String get healthLogCorrect => 'Korrigieren';

  @override
  String get healthLogEditTitle => 'Eintrag korrigieren';

  @override
  String get healthLogStatus => 'Stand';

  @override
  String get healthLogStatusSkipped => 'Ausgelassen';

  @override
  String get healthLogStatusPending => 'Steht aus';

  @override
  String get healthLogWhen => 'Genommen am';

  @override
  String get healthLogPlannedHint =>
      'Eine geplante Einnahme lässt sich zurücknehmen, nicht löschen.';

  @override
  String get healthLogAdhocHint =>
      'Dieser Eintrag stammt aus keinem Plan und lässt sich löschen.';

  @override
  String get healthLogSaved => 'Eintrag gespeichert.';

  @override
  String get healthLogDeleted => 'Eintrag gelöscht.';

  @override
  String get healthLogAdd => 'Einnahme nachtragen';

  @override
  String get healthLogAddMedication => 'Medikament';

  @override
  String get healthLogAdded => 'Einnahme eingetragen.';

  @override
  String get healthVitalEdit => 'Wert ändern';

  @override
  String get healthVitalPlain => 'Wert';

  @override
  String get healthVitalHours => 'Stunden';

  @override
  String get healthVitalMinutes => 'Minuten';

  @override
  String healthSleepValue(int hours, int minutes) {
    return '$hours Std. $minutes Min.';
  }

  @override
  String healthSleepHours(int hours) {
    return '$hours Std.';
  }

  @override
  String get healthMood1 => 'Sehr schlecht';

  @override
  String get healthMood2 => 'Schlecht';

  @override
  String get healthMood3 => 'Geht so';

  @override
  String get healthMood4 => 'Gut';

  @override
  String get healthMood5 => 'Sehr gut';

  @override
  String get wastePickupAdd => 'Abholung hinzufügen';

  @override
  String get wasteOriginSchedule => 'Regelmäßige Abholung';

  @override
  String get wasteOriginOneOff => 'Einmalige Abholung';

  @override
  String get wasteOriginImport =>
      'Aus einem eingelesenen Kalender. Sie ändert sich, wenn der Kalender neu eingelesen wird.';

  @override
  String get wasteMove => 'Verschieben';

  @override
  String get wasteSkip => 'Überspringen';

  @override
  String wasteResetTo(String day) {
    return 'Zurück auf den $day';
  }

  @override
  String get wasteChange => 'Ändern';

  @override
  String get wasteMoved => 'Abholung verschoben.';

  @override
  String get wasteSkipped => 'Abholung übersprungen.';

  @override
  String get wasteResetDone => 'Abholung zurückgesetzt.';

  @override
  String get wasteOneOffEdit => 'Abholung ändern';

  @override
  String get wasteOneOffType => 'Abfallart';

  @override
  String get wasteOneOffDay => 'Tag';

  @override
  String get wasteOneOffNote => 'Notiz';

  @override
  String get wasteOneOffSaved => 'Abholung gespeichert.';

  @override
  String get wasteOneOffDeleted => 'Abholung gelöscht.';

  @override
  String get wasteFailExists =>
      'Für diese Art gibt es an dem Tag schon eine einmalige Abholung.';

  @override
  String get wasteFailGone =>
      'Das gibt es so nicht mehr. Die Abholungen werden neu geladen.';

  @override
  String get wasteFailReadOnly => 'Du darfst die Entsorgung nur lesen.';

  @override
  String get wasteFailNoAccess =>
      'Du hast keinen Zugriff mehr auf die Entsorgung.';

  @override
  String get wasteTypesTitle => 'Abfallarten und Rhythmen';

  @override
  String get wasteTypeAdd => 'Abfallart hinzufügen';

  @override
  String get wasteTypeNew => 'Neue Abfallart';

  @override
  String get wasteTypeEdit => 'Abfallart bearbeiten';

  @override
  String get wasteTypeName => 'Name';

  @override
  String get wasteTypeNameMissing => 'Der Name fehlt.';

  @override
  String get wasteTypeColor => 'Farbe';

  @override
  String get wasteTypePresets => 'Mit einer Vorlage starten';

  @override
  String get wastePresetGeneral => 'Restmüll';

  @override
  String get wastePresetRecycling => 'Wertstoff';

  @override
  String get wastePresetOrganic => 'Bioabfall';

  @override
  String get wastePresetPaper => 'Papier';

  @override
  String get wastePresetGlass => 'Glas';

  @override
  String get wastePresetBulky => 'Sperrmüll';

  @override
  String get wasteTypeArchived => 'Archiviert';

  @override
  String get wasteTypeArchive => 'Archivieren';

  @override
  String get wasteTypeRestore => 'Wiederherstellen';

  @override
  String wasteTypeDeleteTitle(String name) {
    return 'Abfallart „$name“ löschen?';
  }

  @override
  String get wasteTypeDeleteBody => 'Name und Farbe gehen dabei verloren.';

  @override
  String get wasteTypeSaved => 'Abfallart gespeichert.';

  @override
  String wasteTypeArchivedDone(String name) {
    return '„$name“ archiviert.';
  }

  @override
  String wasteTypeRestoredDone(String name) {
    return '„$name“ wiederhergestellt.';
  }

  @override
  String get wasteTypeDeleted => 'Abfallart gelöscht.';

  @override
  String get wasteTypesEmptyTitle => 'Noch keine Abfallarten';

  @override
  String get wasteTypesEmptyBody =>
      'Lege eine Abfallart an, um Abholungen für sie einzutragen.';

  @override
  String get wasteTypesHint =>
      'Am Griff ziehen, um zu ordnen. Die Reihenfolge gilt für den ganzen Haushalt.';

  @override
  String get wasteFailInUse =>
      'Diese Abfallart hat noch Rhythmen oder Abholungen. Archiviere sie stattdessen.';

  @override
  String wasteEveryWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Alle $count Wochen',
      one: 'Wöchentlich',
    );
    return '$_temp0';
  }

  @override
  String wasteEveryMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Alle $count Monate',
      one: 'Monatlich',
    );
    return '$_temp0';
  }

  @override
  String wasteRhythmWeekly(String every, String days) {
    return '$every: $days';
  }

  @override
  String wasteRhythmMonthDay(String every, int day) {
    return '$every am $day.';
  }

  @override
  String wasteRhythmMonthLast(String every) {
    return '$every am letzten Tag';
  }

  @override
  String wasteRhythmMonthWeekday(String every, String ordinal, String weekday) {
    String _temp0 = intl.Intl.selectLogic(ordinal, {
      'first': 'ersten',
      'second': 'zweiten',
      'third': 'dritten',
      'fourth': 'vierten',
      'other': 'letzten',
    });
    return '$every am $_temp0 $weekday';
  }

  @override
  String get wasteRhythmPaused => 'pausiert';

  @override
  String wasteRhythmFrom(String day) {
    return 'ab $day';
  }

  @override
  String wasteRhythmUntil(String day) {
    return 'bis $day';
  }

  @override
  String get wasteRhythmAdd => 'Rhythmus hinzufügen';

  @override
  String get wasteRhythmNew => 'Neuer Rhythmus';

  @override
  String get wasteRhythmEdit => 'Rhythmus bearbeiten';

  @override
  String get wasteRhythmKind => 'Wiederholt sich';

  @override
  String get wasteRhythmKindWeekly => 'Wöchentlich';

  @override
  String get wasteRhythmKindMonthDay => 'Monatlich am Tag';

  @override
  String get wasteRhythmKindMonthWeekday => 'Monatlich am Wochentag';

  @override
  String get wasteRhythmInterval => 'Abstand';

  @override
  String get wasteRhythmLess => 'Abstand verringern';

  @override
  String get wasteRhythmMore => 'Abstand erhöhen';

  @override
  String get wasteRhythmDays => 'An diesen Tagen';

  @override
  String get wasteRhythmFirst => 'Erste Abholung';

  @override
  String get wasteRhythmLastDay => 'Immer am letzten Tag des Monats';

  @override
  String wasteRhythmLastWeekday(String weekday) {
    return 'Immer am letzten $weekday des Monats';
  }

  @override
  String get wasteRhythmEnd => 'Endet am';

  @override
  String get wasteRhythmNoEnd => 'Kein Ende';

  @override
  String get wasteRhythmEndClear => 'Ende entfernen';

  @override
  String get wasteRhythmActive => 'Aktiv';

  @override
  String get wasteRhythmActiveHint =>
      'Pausiert bringt der Rhythmus keine Abholungen.';

  @override
  String get wasteRhythmDaysMissing => 'Wähle mindestens einen Wochentag.';

  @override
  String get wasteRhythmEndsEarly => 'Das Ende liegt vor der ersten Abholung.';

  @override
  String get wasteRhythmSaved => 'Rhythmus gespeichert.';

  @override
  String get wasteRhythmDeleted => 'Rhythmus gelöscht.';

  @override
  String get wasteRhythmDeleteTitle => 'Diesen Rhythmus löschen?';

  @override
  String get wasteRhythmDeleteBody =>
      'Verschobene und übersprungene Abholungen dieses Rhythmus gehen mit verloren.';

  @override
  String get wasteFailStale =>
      'Der Kalender oder die Abfallarten haben sich inzwischen geändert. Prüfe die Zuordnung noch einmal.';

  @override
  String get wasteFailKindGone =>
      'Eine gewählte Abfallart gibt es nicht mehr. Prüfe die Zuordnung noch einmal.';

  @override
  String get wasteFailNoEvents => 'Die Datei enthält keine Kalendereinträge.';

  @override
  String get wasteFailTooLarge => 'Die Datei ist zu groß für den Server.';

  @override
  String get wasteFailTooMany =>
      'Die Datei enthält mehr Einträge oder Bezeichnungen, als der Server einliest. Teile sie auf.';

  @override
  String get wasteSourcesTitle => 'Abfuhrkalender';

  @override
  String get wasteSourceImport => 'Kalenderdatei einlesen';

  @override
  String get wasteSourcesEmptyTitle => 'Noch kein Abfuhrkalender';

  @override
  String get wasteSourcesEmptyBody =>
      'Viele Entsorger bieten ihre Abholtermine als Kalenderdatei (ICS) an. Lies sie hier ein oder abonniere ihre Adresse.';

  @override
  String get wasteSourceFile => 'Datei';

  @override
  String get wasteSourceUrl => 'Abo-Adresse';

  @override
  String wasteSourceCoverage(String from, String to) {
    return '$from – $to';
  }

  @override
  String wasteSourceLastImport(String day) {
    return 'Zuletzt eingelesen am $day';
  }

  @override
  String get wasteSourceNeedsRefresh => 'Bringt keine künftigen Termine mehr.';

  @override
  String get wasteSourceEdit => 'Kalender bearbeiten';

  @override
  String get wasteSourceName => 'Name des Kalenders';

  @override
  String get wasteSourceNameMissing => 'Gib dem Kalender einen Namen.';

  @override
  String get wasteSourceReimport => 'Erneut einlesen';

  @override
  String get wasteSourceReimportHint =>
      'Eine neue Datei ersetzt die Termine dieses Kalenders.';

  @override
  String wasteSourceDeleteTitle(String name) {
    return '„$name“ löschen?';
  }

  @override
  String get wasteSourceDeleteBody =>
      'Die Abholungen aus diesem Kalender verschwinden. Die Abfallarten bleiben.';

  @override
  String get wasteSourceRenamed => 'Kalender umbenannt.';

  @override
  String get wasteSourceDeleted => 'Kalender gelöscht.';

  @override
  String wasteImportDone(String name, int added, int changed, int removed) {
    return '„$name“ eingelesen: $added neu, $changed geändert, $removed entfernt.';
  }

  @override
  String get wasteImportTitle => 'Kalender einlesen';

  @override
  String wasteImportFor(String name) {
    return 'Für „$name“';
  }

  @override
  String wasteImportSummary(int count, String from, String to) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Termine',
      one: '1 Termin',
    );
    return '$_temp0 vom $from bis $to';
  }

  @override
  String get wasteImportSummaryNone =>
      'Der Kalender enthält keine Termine, die der Server einliest.';

  @override
  String wasteImportNoteCancelled(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count abgesagte Einträge sind ausgelassen.',
      one: '1 abgesagter Eintrag ist ausgelassen.',
    );
    return '$_temp0';
  }

  @override
  String wasteImportNoteUnparsable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Einträge ohne lesbares Datum sind ausgelassen.',
      one: '1 Eintrag ohne lesbares Datum ist ausgelassen.',
    );
    return '$_temp0';
  }

  @override
  String wasteImportNoteNoUid(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count Einträge haben keine Kennung; sie werden an Bezeichnung und Tag erkannt.',
      one: '1 Eintrag hat keine Kennung; er wird an Bezeichnung und Tag erkannt.',
    );
    return '$_temp0';
  }

  @override
  String wasteImportNoteDuplicate(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count doppelte Termine sind zusammengefasst.',
      one: '1 doppelter Termin ist zusammengefasst.',
    );
    return '$_temp0';
  }

  @override
  String get wasteImportNoteOther =>
      'Der Server hat einzelne Einträge ausgelassen.';

  @override
  String get wasteImportBlockedTitle =>
      'Diese Einträge kann der Server nicht einlesen:';

  @override
  String wasteImportBlockEndless(String name) {
    return '„$name“ wiederholt sich ohne Ende.';
  }

  @override
  String wasteImportBlockRdate(String name) {
    return '„$name“ zählt Zusatztermine einzeln auf.';
  }

  @override
  String wasteImportBlockOther(String name) {
    return '„$name“ lässt sich nicht einlesen.';
  }

  @override
  String get wasteImportSkipBlocked => 'Ohne diese Einträge einlesen';

  @override
  String get wasteImportNeedSkip =>
      'Bestätige, dass die nicht lesbaren Einträge ausgelassen werden.';

  @override
  String get wasteImportLabels => 'Bezeichnungen';

  @override
  String get wasteImportLabelsHint =>
      'Wähle für jede Bezeichnung, zu welcher Abfallart ihre Termine gehören. Mehrere gehen; nichts gewählt heißt: nicht einlesen.';

  @override
  String wasteImportLabelCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Termine',
      one: '1 Termin',
    );
    return '$_temp0';
  }

  @override
  String get wasteImportNewKind => 'Neue Abfallart';

  @override
  String get wasteImportNewKindName => 'Name der neuen Abfallart';

  @override
  String get wasteImportIgnored => 'Wird nicht eingelesen.';

  @override
  String get wasteImportKindNameMissing =>
      'Gib jeder neuen Abfallart einen Namen.';

  @override
  String get wasteImportNameTooLong =>
      'Ein Name ist zu lang (höchstens 100 Zeichen).';

  @override
  String get wasteImportRun => 'Einlesen';

  @override
  String get wasteImportSourceGone => 'Diesen Kalender gibt es nicht mehr.';

  @override
  String get wasteFailFetchUnreachable =>
      'Unter der Adresse ist der Kalender nicht erreichbar.';

  @override
  String get wasteFailFetchBlocked =>
      'Die Adresse führt in ein privates Netz. Dort ruft der Server nichts ab.';

  @override
  String get wasteFailFetchStatus => 'Die Adresse antwortet mit einem Fehler.';

  @override
  String wasteFetchStatusNumber(int status) {
    return 'Die Adresse antwortet mit einem Fehler ($status).';
  }

  @override
  String get wasteFailFetchTooLarge =>
      'Was die Adresse liefert, ist größer, als der Server annimmt.';

  @override
  String get wasteFailFetchNoEvents => 'Die Adresse liefert keinen Kalender.';

  @override
  String get wasteFetchOther => 'Der Abruf ist gescheitert.';

  @override
  String get wasteFailNothingNew =>
      'Die Adresse liefert nichts Neues. Es gibt nichts zuzuordnen.';

  @override
  String get wasteFailUrlInvalid => 'Das ist keine Webadresse.';

  @override
  String get wasteFailUrlNotHttps =>
      'Der Server nimmt nur Adressen, die mit https:// beginnen.';

  @override
  String get wasteFailBusy =>
      'Der Server ruft diese Adresse gerade ab. Versuch es gleich noch einmal.';

  @override
  String get wasteSourceSubscribe => 'Kalender abonnieren';

  @override
  String get wasteSourceNeverRead => 'noch nichts eingelesen';

  @override
  String get wasteSourceMappingOpen => 'Zuordnung offen';

  @override
  String get wasteSourceFetchFailed => 'Letzter Abruf gescheitert';

  @override
  String get wasteUrlAddress => 'Adresse';

  @override
  String get wasteUrlAddressHint =>
      'Die Adresse der Kalenderdatei (ICS), wie der Entsorger sie nennt.';

  @override
  String get wasteUrlMissing => 'Gib die Adresse des Kalenders ein.';

  @override
  String get wasteUrlInterval => 'Abrufen';

  @override
  String get wasteUrlHourly => 'stündlich';

  @override
  String get wasteUrlDaily => 'täglich';

  @override
  String get wasteUrlWeekly => 'wöchentlich';

  @override
  String wasteUrlEveryHours(int count) {
    return 'alle $count Stunden';
  }

  @override
  String wasteUrlEveryDays(int count) {
    return 'alle $count Tage';
  }

  @override
  String wasteUrlEveryMinutes(int count) {
    return 'alle $count Minuten';
  }

  @override
  String get wasteUrlSubscribeRun => 'Abonnieren';

  @override
  String wasteUrlSubscribedFailed(String name, String reason) {
    return '„$name“ ist abonniert, der erste Abruf ist aber gescheitert: $reason';
  }

  @override
  String wasteSourceUnchanged(String name) {
    return '„$name“ ist unverändert.';
  }

  @override
  String wasteSourceRefreshFailed(String reason) {
    return 'Abruf gescheitert: $reason';
  }

  @override
  String wasteSourceFetched(String how) {
    return 'Abruf: $how';
  }

  @override
  String get wasteSourceFixed =>
      'Adresse und Abstand lassen sich nicht ändern. Für eine andere Adresse abonnierst du den Kalender neu.';

  @override
  String get wasteSourceMappingOpenBody =>
      'Der Kalender nennt etwas, über das noch niemand entschieden hat. Bis dahin ruft der Server ihn nicht von selbst ab.';

  @override
  String get wasteSourceReview => 'Zuordnung prüfen';

  @override
  String get wasteSourceRefreshNow => 'Jetzt aktualisieren';

  @override
  String wasteSourceNextAttempt(String when) {
    return 'Nächster Versuch: $when';
  }

  @override
  String get wasteSourceMappings => 'Zuordnungen';

  @override
  String get wasteSourceMappingsHint =>
      'Welche Bezeichnung zu welcher Abfallart gehört.';

  @override
  String get wasteMappingsNote =>
      'Eine Änderung gilt ab dem nächsten Einlesen. Abholungen, die schon eingelesen sind, bleiben, wie sie sind.';

  @override
  String get wasteMappingsEmpty =>
      'Noch keine Zuordnungen. Sie entstehen, wenn der Kalender zum ersten Mal eingelesen wird.';

  @override
  String get wasteMappingsSaved => 'Zuordnungen gespeichert.';

  @override
  String get wasteProfileTitle => 'Zuordnungsprofil';

  @override
  String get wasteProfileBody =>
      'Das Profil hält fest, welche Bezeichnung zu welcher Abfallart gehört. Als Datei lässt es sich weitergeben und für einen anderen Kalender oder Haushalt einlesen.';

  @override
  String get wasteProfileShare => 'Profil teilen';

  @override
  String get wasteProfileImport => 'Profil einlesen';

  @override
  String get wasteProfileNoApp =>
      'Auf diesem Gerät nimmt keine App die Datei an.';

  @override
  String get wasteProfileShareFailed =>
      'Die Datei konnte nicht weitergegeben werden.';

  @override
  String get wasteProfileInvalid => 'Diese Datei ist kein Zuordnungsprofil.';

  @override
  String get wasteProfileReviewTitle => 'Zuordnungsprofil prüfen';

  @override
  String wasteProfileApplicable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Zuordnungen werden übernommen.',
      one: '1 Zuordnung wird übernommen.',
      zero: 'Es gibt nichts zu übernehmen.',
    );
    return '$_temp0';
  }

  @override
  String get wasteProfileApply => 'Übernehmen';

  @override
  String get wasteProfileApplied => 'Zuordnungsprofil übernommen.';

  @override
  String wasteProfileEntry(String label, String type) {
    return '$label → $type';
  }

  @override
  String get wasteProfileStatusApplicable => 'Wird übernommen';

  @override
  String get wasteProfileStatusUnchanged => 'Stimmt schon';

  @override
  String get wasteProfileStatusUnmatchedPattern =>
      'Keine solche Bezeichnung in diesem Kalender';

  @override
  String get wasteProfileStatusUnmatchedType => 'Keine Abfallart dieses Namens';

  @override
  String get wasteProfileStatusAmbiguous =>
      'Mehrere Abfallarten tragen diesen Namen';

  @override
  String get wasteProfileStatusOther => 'Wird nicht übernommen';

  @override
  String wasteOriginImportNamed(String name) {
    return 'Aus dem eingelesenen Kalender „$name“. Sie ändert sich, wenn der Kalender neu eingelesen wird.';
  }

  @override
  String get scheduleStatsTitle => 'Auswertung';

  @override
  String get scheduleStatsRange => 'Zeitraum';

  @override
  String get scheduleStatsRangeCurrent => 'Aktueller Monat';

  @override
  String get scheduleStatsRangeMonths => 'Volle Monate';

  @override
  String get scheduleStatsRangeCustom => 'Eigener Zeitraum';

  @override
  String get scheduleStatsMonthFrom => 'Monat von';

  @override
  String get scheduleStatsMonthTo => 'Monat bis';

  @override
  String scheduleStatsPeriod(String from, String to) {
    return '$from bis $to';
  }

  @override
  String get scheduleStatsEmpty =>
      'Keine Schichteinträge im gewählten Zeitraum.';

  @override
  String get scheduleStatsCount => 'Schichtanzahl';

  @override
  String get scheduleStatsShifts => 'Schichten';

  @override
  String scheduleStatsFreeDays(int count) {
    return 'Freie Tage: $count';
  }

  @override
  String get scheduleStatsTotalHours => 'Stunden gesamt';

  @override
  String get scheduleStatsPlanned => 'geplant';

  @override
  String get scheduleStatsOvertime => 'Überstunden';

  @override
  String scheduleStatsOvertimeNote(int hours) {
    return 'Über $hours Std. in 7 aufeinanderfolgenden Tagen dieses Zeitraums';
  }

  @override
  String get scheduleStatsCountHint =>
      'Anzahl der geplanten Schichten nach Schichtart.';

  @override
  String get scheduleStatsHoursTitle => 'Stunden je Schichtart';

  @override
  String get scheduleStatsHoursHint => 'Geplante Stunden nach Schichtart.';

  @override
  String get scheduleStatsNoHours =>
      'Keine Schichtart in diesem Zeitraum hat Zeiten.';

  @override
  String scheduleStatsHours(String value) {
    return '$value h';
  }

  @override
  String scheduleStatsOver(String value) {
    return '+$value h';
  }

  @override
  String scheduleStatsRow(String name, String value) {
    return '$name: $value';
  }

  @override
  String get scheduleStatsInvalidRange =>
      'Bitte wähle einen gültigen Zeitraum.';

  @override
  String scheduleStatsTooLong(int days) {
    return 'Der Zeitraum darf höchstens $days Tage lang sein.';
  }

  @override
  String get scheduleStatsLast => 'Zuletzt geladene Auswertung';

  @override
  String get scheduleStatsShare => 'Teilen';

  @override
  String get scheduleStatsPrint => 'Drucken';

  @override
  String get scheduleStatsDocTitle => 'Auswertung des Schichtplans';

  @override
  String scheduleStatsDocName(String from, String to) {
    return 'Schichtplan-Auswertung $from bis $to';
  }

  @override
  String get scheduleStatsNoShare =>
      'Auf diesem Gerät nimmt keine App den Text an.';

  @override
  String get scheduleStatsNoPrint => 'Dieses Gerät kann nicht drucken.';

  @override
  String get scheduleStatsOutFailed =>
      'Die Auswertung ließ sich nicht weitergeben.';

  @override
  String get scheduleOvertimeTitle => 'Überstunden einstellen';

  @override
  String get scheduleOvertimeTrack => 'Überstunden verfolgen';

  @override
  String get scheduleOvertimeTrackHint =>
      'Ausschalten, wenn die Auswertung gar keine Überstunden markieren soll.';

  @override
  String get scheduleWeeklyHours => 'Wochenstunden';

  @override
  String get scheduleWeeklyHoursHint =>
      'Dein eigener Richtwert. Die Auswertung markiert Überstunden, sobald 7 aufeinanderfolgende Tage im gewählten Zeitraum ihn überschreiten.';

  @override
  String scheduleWeeklyHoursFault(int min, int max) {
    return 'Gib eine ganze Zahl von $min bis $max ein.';
  }

  @override
  String get scheduleStatsFailUnanswered => 'Der Server hat nicht geantwortet.';

  @override
  String get scheduleStatsFailRead => 'Die Auswertung ließ sich nicht lesen.';

  @override
  String get schedulePastTitle => 'Frühere Tage';

  @override
  String get schedulePastHint =>
      'Deine Tage der letzten drei Monate. Was davor liegt, zählt die Auswertung.';

  @override
  String schedulePastHintFor(String name) {
    return 'Die Tage von $name in den letzten drei Monaten. Was davor liegt, zählt die Auswertung.';
  }

  @override
  String get schedulePastEmpty => 'Keine früheren Tage geplant';

  @override
  String scheduleHolidayPublic(String name) {
    return 'Feiertag: $name';
  }

  @override
  String scheduleHolidaySchool(String name) {
    return 'Ferien: $name';
  }

  @override
  String get adminTitle => 'Verwaltung';

  @override
  String get adminTileNone => 'Mit Passwort anmelden';

  @override
  String get adminTileLocked => 'Gesperrt';

  @override
  String adminOpenUntil(String time) {
    return 'Offen bis $time';
  }

  @override
  String get adminIntro =>
      'Was nur Admins dürfen und was dein eigenes Konto betrifft, erlaubt der Server einem angemeldeten Gerät nicht. Dafür meldest du dich hier zusätzlich mit deinem Passwort an.';

  @override
  String get adminKeepOk =>
      'Die App bewahrt die Anmeldung verschlüsselt auf diesem Gerät auf. Danach genügt zum Entsperren dein Fingerabdruck, dein Gesicht oder die Gerätesperre.';

  @override
  String get adminKeepOkStrict =>
      'Die App bewahrt die Anmeldung verschlüsselt auf diesem Gerät auf. Danach genügt zum Entsperren dein Fingerabdruck oder dein Gesicht.';

  @override
  String get adminKeepNoLock =>
      'Dieses Gerät hat keine Gerätesperre. Die Anmeldung wird deshalb nicht aufbewahrt: Nach der gewählten Zeit brauchst du wieder dein Passwort.';

  @override
  String get adminKeepUnsupported =>
      'Dieses Gerät kann die Anmeldung nicht geschützt aufbewahren. Nach der gewählten Zeit brauchst du wieder dein Passwort.';

  @override
  String adminAccount(String name) {
    return 'Konto: $name';
  }

  @override
  String get adminErrorPassword => 'Das Passwort stimmt nicht.';

  @override
  String get adminErrorPasswordOff =>
      'Auf diesem Server ist die Anmeldung mit Passwort abgeschaltet. Die Verwaltung bleibt in der Web-App.';

  @override
  String get adminErrorOtherAccount =>
      'Diese Anmeldung gehört nicht zum Konto dieses Geräts.';

  @override
  String get adminErrorOffline => 'Das geht nur mit Verbindung zum Server.';

  @override
  String get adminErrorEnded =>
      'Die Anmeldung wurde am Server beendet. Melde dich wieder mit deinem Passwort an.';

  @override
  String get adminErrorKeyGone =>
      'Die Fingerabdrücke oder die Sperre dieses Geräts haben sich geändert. Melde dich wieder mit deinem Passwort an. Die frühere Anmeldung läuft am Server aus.';

  @override
  String get adminErrorLockout =>
      'Zu viele Versuche. Das Gerät lässt gerade niemanden hinein; versuche es später.';

  @override
  String get adminLockedText => 'Die Verwaltung ist gesperrt.';

  @override
  String get adminLockedHint =>
      'Entsperre sie mit Fingerabdruck, Gesicht oder der Sperre dieses Geräts.';

  @override
  String get adminLockedHintStrict =>
      'Entsperre sie mit Fingerabdruck oder Gesicht.';

  @override
  String get adminUnlock => 'Entsperren';

  @override
  String get adminLockNow => 'Jetzt sperren';

  @override
  String get adminSignOut => 'Verwaltung abmelden';

  @override
  String get adminSignOutConfirm => 'Verwaltung abmelden?';

  @override
  String get adminSignOutDetail =>
      'Die Anmeldung endet am Server. Danach brauchst du hier wieder dein Passwort.';

  @override
  String get adminSignedOut => 'Verwaltung abgemeldet.';

  @override
  String get adminSignedOutNotReached =>
      'Verwaltung abgemeldet. Der Server hat davon nichts erfahren: Die Anmeldung läuft dort aus. Sofort beendet sie „Auf anderen Geräten abmelden“ in der Web-App; das meldet auch diese App ab.';

  @override
  String get adminOpenAdmin => 'Mit Admin-Rechten';

  @override
  String get adminOpenMember =>
      'Ohne Admin-Rechte: Offen ist, was dein eigenes Konto betrifft.';

  @override
  String get adminAfterKept =>
      'Danach genügt zum Entsperren Fingerabdruck, Gesicht oder Gerätesperre.';

  @override
  String get adminAfterKeptStrict =>
      'Danach genügt zum Entsperren Fingerabdruck oder Gesicht.';

  @override
  String get adminAfterNotKept =>
      'Danach endet die Anmeldung, und du brauchst wieder dein Passwort.';

  @override
  String get adminHoldTitle => 'Entsperren gilt für';

  @override
  String get adminHoldHint =>
      'Danach sperrt sich die Verwaltung. Eine Änderung gilt ab dem nächsten Entsperren.';

  @override
  String adminHoldMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Minuten',
      one: '1 Minute',
    );
    return '$_temp0';
  }

  @override
  String get adminHoldHour => '1 Stunde';

  @override
  String get adminPromptKeepTitle => 'Anmeldung aufbewahren';

  @override
  String get adminPromptKeepSubtitle =>
      'Danach genügt das zum Entsperren der Verwaltung.';

  @override
  String get adminPromptUnlockTitle => 'Verwaltung entsperren';

  @override
  String get adminPromptBookTitle => 'Buchung bestätigen';

  @override
  String get adminBookNotConfirmed =>
      'Nicht bestätigt, es wurde nichts geändert.';

  @override
  String get adminPromptSignOutSubtitle =>
      'Damit die Anmeldung am Server endet.';

  @override
  String get adminMyProfile => 'Mein Profil';

  @override
  String get adminMyProfileHint =>
      'Name, Bild, Farbe, Telefon, E-Mail, Geburtstag';

  @override
  String get adminChangePassword => 'Passwort ändern';

  @override
  String get adminChangePasswordHint =>
      'Meldet alle anderen Geräte und Browser des Kontos ab';

  @override
  String get adminTwoFactor => 'Zweiter Faktor';

  @override
  String get adminTwoFactorHint =>
      'Code aus einer Authenticator-App bei der Anmeldung';

  @override
  String get householdAreasTitle => 'Bereiche des Haushalts';

  @override
  String get householdAreasEntryHint =>
      'Bereiche für alle ein- und ausschalten';

  @override
  String get householdAreasHint =>
      'Ein ausgeschalteter Bereich verschwindet für alle im Haushalt, in der App und in der Web-App. Seine Daten bleiben erhalten.';

  @override
  String get memberOrderTitle => 'Reihenfolge der Mitglieder';

  @override
  String get memberOrderEntryHint =>
      'In dieser Folge erscheinen die Mitglieder für alle';

  @override
  String get memberOrderHint =>
      'Diese Reihenfolge gilt im ganzen Haushalt, in der App und in der Web-App: in Auswahlen, Filtern und Übersichten. Zum Ändern am Griff ziehen.';

  @override
  String get memberOrderSingle =>
      'Ein einzelnes Mitglied hat keine Reihenfolge.';

  @override
  String memberOrderHandle(String name) {
    return '$name verschieben';
  }

  @override
  String get memberOrderChanged =>
      'Die Mitglieder haben sich inzwischen geändert. Die Liste ist neu gelesen.';

  @override
  String get memberOrderNeedsAdmin =>
      'Die Reihenfolge der Mitglieder legt ein Admin mit angemeldeter Verwaltung fest (Mehr → Verwaltung).';

  @override
  String get holidaySetupTitle => 'Feiertage und Ferien';

  @override
  String get holidaySetupEntryHint =>
      'Welche Feiertage und Schulferien alle sehen';

  @override
  String get holidaySetupHint =>
      'Feiertage und Schulferien erscheinen bei den Tagen des Schichtplans, in der App und in der Web-App. Die Einstellung gilt für den ganzen Haushalt.';

  @override
  String get holidayCountry => 'Land';

  @override
  String get holidayCountryNone => 'Keine Feiertage';

  @override
  String get holidaySubdivision => 'Region';

  @override
  String get holidaySubdivisionNone => 'Ganzes Land';

  @override
  String get holidayGroup => 'Ferien-Gruppe';

  @override
  String get holidayGroupNone => 'Keine Gruppe';

  @override
  String get holidayGroupHint =>
      'Wo eine Region mehrere Gemeinschaften mit eigenen Schulferien hat.';

  @override
  String get holidayShowPublic => 'Gesetzliche Feiertage zeigen';

  @override
  String get holidayShowSchool => 'Schulferien zeigen';

  @override
  String get holidaySchoolUnavailable =>
      'Für dieses Land kennt der Server keine Schulferien.';

  @override
  String get holidayColor => 'Farbe';

  @override
  String holidayLastSync(String when) {
    return 'Zuletzt abgerufen: $when';
  }

  @override
  String get holidayNeverSynced => 'Noch nie abgerufen.';

  @override
  String get holidaySetupSaved => 'Gespeichert. Die Feiertage sind abgerufen.';

  @override
  String get holidaySetupSavedNone => 'Gespeichert.';

  @override
  String get holidaySetupNeedsAdmin =>
      'Feiertage und Ferien richtet ein Admin mit angemeldeter Verwaltung ein (Mehr → Verwaltung).';

  @override
  String get householdRegionTitle => 'Region und Sprache';

  @override
  String get householdRegionEntryHint =>
      'Währung, Zahlen- und Datumsformat, Sprache gespeicherter Einträge, Zeitzone';

  @override
  String get householdRegionHint =>
      'Gilt für den ganzen Haushalt, in der App und in der Web-App. Jede Wahl ist sofort gespeichert.';

  @override
  String get dataLanguageLabel => 'Sprache gespeicherter Einträge';

  @override
  String get dataLanguageHint =>
      'Sprache, in der Yuvomi selbst erzeugte Einträge speichert, etwa Geburtstags-Termine. Wirkt nicht auf die Anzeige der App.';

  @override
  String get automatic => 'Automatisch';

  @override
  String automaticWith(String value) {
    return 'Automatisch ($value)';
  }

  @override
  String get currencyLabel => 'Währung';

  @override
  String get currencyHint => 'Gilt für alle Beträge des Haushalts.';

  @override
  String get timezoneLabel => 'Zeitzone';

  @override
  String get timezoneHint =>
      'Bestimmt, welcher Tag „heute“ ist, wann Erinnerungen kommen und mit welcher Uhrzeit Termine ohne eigene Zone gelten.';

  @override
  String get timezoneSearch => 'Zeitzone suchen';

  @override
  String get householdRegionSaved => 'Gespeichert.';

  @override
  String get householdRegionNeedsAdmin =>
      'Region, Sprache, Währung und Zeitzone stellt ein Admin mit angemeldeter Verwaltung ein (Mehr → Verwaltung).';

  @override
  String get weatherLocationTitle => 'Ort fürs Wetter';

  @override
  String get weatherLocationEntryHint =>
      'Für das Wetter auf „Heute“ und der Übersicht der Web-App';

  @override
  String get weatherLocationHint =>
      'Für diesen Ort zeigen „Heute“ und die Übersicht der Web-App das Wetter. Mitglieder können unter „Eigene Einstellungen“ › „Mein Standort“ einen eigenen Ort hinterlegen.';

  @override
  String get weatherSourceLabel => 'Wetter';

  @override
  String get weatherSourceNone => 'Nicht eingerichtet';

  @override
  String get weatherSourceSaved => 'Open-Meteo';

  @override
  String get weatherSourceServer => 'Open-Meteo aus der Serverkonfiguration';

  @override
  String get weatherPlaceLabel => 'Ort';

  @override
  String get weatherPlacePlaceholder => 'Stadt oder Gemeinde';

  @override
  String get weatherPlaceHint =>
      'Gesucht wird beim Wetterdienst Open-Meteo. Dabei geht nur der Ortsname hinaus.';

  @override
  String get weatherPlaceSearch => 'Suchen';

  @override
  String weatherPlaceCurrent(String place) {
    return 'Ort: $place';
  }

  @override
  String get weatherPlaceNone => 'Noch kein Ort gewählt.';

  @override
  String get weatherPlaceNotFound =>
      'Kein Ort mit diesem Namen gefunden. Häng das Land an, z. B. „Halle, Deutschland“.';

  @override
  String get weatherPlaceTooShort => 'Gib mindestens zwei Zeichen ein.';

  @override
  String get weatherPlaceUnavailable =>
      'Die Ortssuche ist gerade nicht erreichbar. Versuch es gleich noch einmal.';

  @override
  String get weatherPlaceRequired =>
      'Such einen Ort und wähl ihn aus der Liste.';

  @override
  String get weatherUnitsLabel => 'Einheiten';

  @override
  String get weatherUnitsMetric => '°C, km/h';

  @override
  String get weatherUnitsImperial => '°F, mph';

  @override
  String get weatherAutoLocateLabel =>
      'Standort automatisch alle 30 Minuten aktualisieren';

  @override
  String get weatherAutoLocateHint =>
      'Gilt für alle, die es unter „Mein Standort“ nicht selbst einstellen: Solange die App vorn oder die Übersicht der Web-App offen ist, folgt ihr eigener Standort dem Gerät. Die App fragt dafür nie von sich aus nach der Standortfreigabe.';

  @override
  String get weatherRemove => 'Wetter abschalten';

  @override
  String get weatherRemoveTitle => 'Wetter abschalten?';

  @override
  String get weatherRemoved => 'Wetter abgeschaltet.';

  @override
  String get weatherLocationSaved => 'Gespeichert.';

  @override
  String get weatherLocationNeedsAdmin =>
      'Den Ort fürs Wetter stellt ein Admin mit angemeldeter Verwaltung ein (Mehr → Verwaltung).';

  @override
  String get membersTitle => 'Mitglieder';

  @override
  String get membersEntryHint => 'Konten anlegen, ändern und entfernen';

  @override
  String get membersAdd => 'Mitglied hinzufügen';

  @override
  String get membersYou => 'Ich';

  @override
  String get membersAdmin => 'Admin';

  @override
  String get membersAdminHint =>
      'Darf die Verwaltung öffnen und den Haushalt einrichten.';

  @override
  String get membersAdminOwn =>
      'Gibst du die Rolle ab, kann sie dir nur ein anderer Admin zurückgeben.';

  @override
  String get membersFormer => 'Ehemalig';

  @override
  String get membersWorker => 'Haushaltshilfe';

  @override
  String get membersNewTitle => 'Neues Mitglied';

  @override
  String get membersEditTitle => 'Mitglied ändern';

  @override
  String get membersDisplayName => 'Anzeigename';

  @override
  String get membersNameMissing => 'Gib einen Namen ein.';

  @override
  String get membersUsername => 'Benutzername';

  @override
  String get membersUsernameHint =>
      'Zum Anmelden: 3 bis 64 Zeichen, Buchstaben ohne Umlaute, Ziffern, Punkt, Bindestrich und Unterstrich.';

  @override
  String get membersUsernameInvalid =>
      'Der Benutzername braucht 3 bis 64 Zeichen und darf nur Buchstaben ohne Umlaute, Ziffern, Punkt, Bindestrich und Unterstrich enthalten.';

  @override
  String get membersUsernameTaken =>
      'Diesen Benutzernamen hat schon ein anderes Konto.';

  @override
  String get membersPassword => 'Passwort';

  @override
  String get membersPasswordHint =>
      'Mindestens 8 Zeichen. Das Mitglied kann es später selbst ändern.';

  @override
  String get membersNewPassword => 'Neues Passwort (optional)';

  @override
  String get membersNewPasswordHint =>
      'Leer lassen, damit das Passwort bleibt.';

  @override
  String get membersPasswordMissing => 'Gib ein Passwort ein.';

  @override
  String get membersPasswordShort =>
      'Das Passwort braucht mindestens 8 Zeichen.';

  @override
  String get membersFamilyRole => 'Familienrolle';

  @override
  String get familyRoleDad => 'Vater';

  @override
  String get familyRoleMom => 'Mutter';

  @override
  String get familyRoleParent => 'Elternteil';

  @override
  String get familyRoleChild => 'Kind';

  @override
  String get familyRoleGrandparent => 'Großelternteil';

  @override
  String get familyRoleRelative => 'Verwandte/r';

  @override
  String get familyRoleOther => 'Familienmitglied';

  @override
  String get membersPhone => 'Telefonnummer (optional)';

  @override
  String get membersEmail => 'E-Mail (optional)';

  @override
  String get membersBirthday => 'Geburtstag (optional)';

  @override
  String get membersBirthdayNone => 'Kein Geburtstag';

  @override
  String get membersBirthdayClear => 'Geburtstag entfernen';

  @override
  String get membersContactHint =>
      'Telefon, E-Mail und Geburtstag gehen in die Kontakte und Geburtstage des Haushalts.';

  @override
  String get membersRemove => 'Entfernen';

  @override
  String membersRemoveTitle(String name) {
    return '$name entfernen?';
  }

  @override
  String membersRemoveDetail(String name) {
    return 'Zeigen noch Einträge auf $name, bleibt das Konto als ehemalig stehen und kann sich nicht mehr anmelden; sonst ist es gelöscht.';
  }

  @override
  String membersDeleted(String name) {
    return '$name gelöscht.';
  }

  @override
  String membersDeactivated(String name) {
    return '$name deaktiviert. Die Einträge bleiben erhalten.';
  }

  @override
  String membersAdded(String name) {
    return '$name hinzugefügt.';
  }

  @override
  String membersUpdated(String name) {
    return '$name aktualisiert.';
  }

  @override
  String get membersLastAdmin => 'Mindestens ein Admin muss bleiben.';

  @override
  String get membersOwnAccount =>
      'Dein eigenes Konto kannst du nicht entfernen.';

  @override
  String get membersGone => 'Dieses Mitglied gibt es nicht mehr.';

  @override
  String get membersNeedsAdmin =>
      'Mitglieder verwaltet ein Admin mit angemeldeter Verwaltung (Mehr → Verwaltung).';

  @override
  String get invitesTitle => 'Einladungen';

  @override
  String get invitesHint =>
      'Lade neue Mitglieder per Link ein. Ihr Passwort legen sie selbst fest. Ein Link gilt sieben Tage.';

  @override
  String get invitesEmpty => 'Es ist keine Einladung offen.';

  @override
  String get invitesUntitled => 'Offene Einladung';

  @override
  String invitesExpires(String date) {
    return 'Gültig bis $date';
  }

  @override
  String get invitesAdd => 'Einladung erstellen';

  @override
  String get invitesCreate => 'Erstellen';

  @override
  String get invitesDone => 'Fertig';

  @override
  String get invitesPreset => 'Startrechte';

  @override
  String get invitesPresetRestricted => 'Ohne persönliche Bereiche';

  @override
  String get invitesPresetRole => 'Wie das Rollenprofil';

  @override
  String get invitesPresetRestrictedHint =>
      'Gesundheit, Budget und Dokumente bleiben gesperrt. Freigeben kannst du sie jederzeit unter Rollen und Rechte.';

  @override
  String get invitesPresetRoleHint =>
      'Das Mitglied bekommt, was das Rollenprofil seiner Familienrolle erlaubt.';

  @override
  String get invitesUsernameHint =>
      'Optional. Bleibt das Feld leer, wählt die eingeladene Person den Namen selbst.';

  @override
  String get invitesSendEmail => 'Einladung per E-Mail senden';

  @override
  String get invitesLinkTitle => 'Einladungslink';

  @override
  String get invitesLinkOnce =>
      'Dieser Link wird nur jetzt angezeigt. Gib ihn weiter, bevor du die Seite verlässt.';

  @override
  String get invitesShare => 'Teilen';

  @override
  String get invitesShareSubject => 'Einladung zu Yuvomi';

  @override
  String get invitesCopy => 'Kopieren';

  @override
  String get invitesCopied => 'Link kopiert.';

  @override
  String get invitesEmailSent => 'Die Einladung wurde per E-Mail verschickt.';

  @override
  String get invitesEmailNotSent =>
      'Es ist kein E-Mail-Versand eingerichtet. Gib den Link selbst weiter.';

  @override
  String get invitesRevoke => 'Widerrufen';

  @override
  String get invitesRevokeTitle => 'Diese Einladung widerrufen?';

  @override
  String get invitesRevokeDetail =>
      'Ein verschickter oder kopierter Link hört sofort auf zu funktionieren. Für ein Konto musst du die Person erneut einladen.';

  @override
  String get invitesRevoked => 'Die Einladung wurde widerrufen.';

  @override
  String get invitesNeedsAdmin =>
      'Einladungen verwaltet ein Admin mit angemeldeter Verwaltung (Mehr → Verwaltung).';

  @override
  String get twoFactorRequiredSetUp =>
      'Dieser Haushalt verlangt die Zwei-Faktor-Anmeldung. Richte sie ein.';

  @override
  String get twoFactorHouseholdTitle => 'Zwei-Faktor-Anmeldung';

  @override
  String get twoFactorHouseholdEntryHint =>
      'Wer sie eingerichtet hat, Pflicht für alle';

  @override
  String get twoFactorHouseholdHint =>
      'Wer im Haushalt bereits einen zweiten Faktor eingerichtet hat, und ob er für alle Pflicht ist.';

  @override
  String get twoFactorHouseholdRequire => 'Für alle verpflichtend';

  @override
  String get twoFactorHouseholdRequireHint =>
      'Niemand wird ausgesperrt: Wer noch keinen zweiten Faktor hat, bekommt einen Hinweis, und abschalten kann ihn keiner mehr.';

  @override
  String get twoFactorHouseholdMemberOn => 'eingerichtet';

  @override
  String get twoFactorHouseholdMemberOff => 'nicht eingerichtet';

  @override
  String get twoFactorHouseholdNeedsAdmin =>
      'Die Zwei-Faktor-Anmeldung des Haushalts verwaltet ein Admin mit angemeldeter Verwaltung (Mehr → Verwaltung).';

  @override
  String get membersSignOut => 'Auf allen Geräten abmelden';

  @override
  String get membersSignOutHint =>
      'Für ein verlorenes Handy: beendet jede Anmeldung des Kontos, in der App und im Browser.';

  @override
  String membersSignOutTitle(String name) {
    return '$name auf allen Geräten abmelden?';
  }

  @override
  String membersSignOutDetail(String name) {
    return 'Jedes Handy, Tablet und jeder Browser, auf dem $name angemeldet ist, wird sofort abgemeldet. Danach meldet $name sich mit dem Passwort neu an.';
  }

  @override
  String membersSignedOut(String name) {
    return '$name ist auf allen Geräten abgemeldet.';
  }

  @override
  String get permTitle => 'Rollen und Rechte';

  @override
  String get permEntryHint =>
      'Was jede Rolle und jedes Mitglied sehen und ändern darf';

  @override
  String get permIntro =>
      'Lege fest, welche Bereiche, Widgets der Übersicht und weiteren Rechte jede Familienrolle hat; einzelne Mitglieder können davon abweichen. Ohne Einstellung hat jede Rolle vollen Zugriff, Admins immer.';

  @override
  String get permByRole => 'Nach Rolle';

  @override
  String get permByMember => 'Nach Mitglied';

  @override
  String get permRoleLegend =>
      'Gilt für alle Mitglieder mit dieser Familienrolle, sofern für das Mitglied nichts Eigenes gesetzt ist.';

  @override
  String get permMemberLegend =>
      'Gilt nur für dieses Mitglied und geht der Rolle vor.';

  @override
  String get permModules => 'Bereiche';

  @override
  String get permWidgets => 'Weitere Widgets der Übersicht';

  @override
  String get permDetails => 'Widgets und weitere Rechte';

  @override
  String get permAccessNone => 'Kein Zugriff';

  @override
  String get permAccessRead => 'Nur lesen';

  @override
  String get permAccessWrite => 'Voll';

  @override
  String get permWidgetBlocked => 'Gesperrt';

  @override
  String get permWidgetAllowed => 'Verfügbar';

  @override
  String get permCapabilityBlocked => 'Nicht erlaubt';

  @override
  String get permCapabilityAllowed => 'Erlaubt';

  @override
  String permInherited(String level) {
    return 'Wie die Rolle ($level)';
  }

  @override
  String get permModuleLocked => 'Bereich gesperrt';

  @override
  String get permSummaryFull => 'Voller Zugriff auf alle Bereiche und Widgets.';

  @override
  String permDeviations(String list) {
    return 'Abweichungen: $list';
  }

  @override
  String permChildStart(String list) {
    return 'Neue Kinderkonten bekommen beim Anlegen zusätzlich eigene Startrechte: $list. Danach stehen sie beim jeweiligen Mitglied.';
  }

  @override
  String get permAdminText =>
      'Admins haben immer vollen Zugriff und lassen sich nicht einschränken.';

  @override
  String get permNoMembers => 'Keine Mitglieder vorhanden.';

  @override
  String get permNoRoles => 'Der Server nennt keine Familienrollen.';

  @override
  String permSaved(String name) {
    return 'Rechte für $name gespeichert.';
  }

  @override
  String get permReset => 'Auf Standard zurücksetzen';

  @override
  String permResetTitle(String name) {
    return 'Alle Rechte für $name auf Standard zurücksetzen?';
  }

  @override
  String get permResetDetail =>
      'Alle bisherigen Einschränkungen entfallen. Bei einer Familienrolle gilt das für jedes Mitglied mit dieser Rolle.';

  @override
  String get permNeedsAdmin =>
      'Rollen und Rechte verwaltet ein Admin mit angemeldeter Verwaltung (Mehr → Verwaltung).';

  @override
  String get permWidgetCycle => 'Zyklus';

  @override
  String get permWidgetFasting => 'Fasten';

  @override
  String get permWidgetNutrition => 'Nährwerte';

  @override
  String get permWidgetPantry => 'Läuft bald ab';

  @override
  String get permWidgetFamily => 'Familie';

  @override
  String get permWidgetWeather => 'Wetter';

  @override
  String get permWidgetClock => 'Uhr';

  @override
  String get permWidgetMetrics => 'Kennzahlen';

  @override
  String get permWidgetCountdown => 'Stichtage';

  @override
  String get permWidgetQuicklinks => 'Schnellzugriffe';

  @override
  String get permCapabilityNoteCategories =>
      'Gemeinsame Notizkategorien verwalten';

  @override
  String get permCapabilityFasting => 'Fasten verwenden';

  @override
  String get permCapabilityHousekeepingAmounts => 'Löhne und Zahlungen sehen';

  @override
  String get permCapabilityCalendarEditOthers => 'Termine anderer ändern';

  @override
  String get permCapabilityNotesEditOthers => 'Notizen anderer ändern';

  @override
  String get permCapabilityInventoryEditOthers => 'Gegenstände anderer ändern';

  @override
  String get permCapabilityInventoryPrices => 'Kaufpreise sehen';

  @override
  String get permCapabilityTasksReorder => 'Reihenfolge der Familie ändern';

  @override
  String get membersCaregivers => 'Darf Gesundheitsdaten eintragen';

  @override
  String get membersCaregiversHint =>
      'Diese Personen dürfen für dieses Mitglied Vitalwerte, Medikamente, Laborwerte und Aktivitäten eintragen und dabei auch dessen private Einträge sehen. Das Zyklus-Tagebuch bleibt ausgenommen.';

  @override
  String get preventionTitle => 'Vorsorge-Arten';

  @override
  String get preventionEntryHint =>
      'Impfungen und Untersuchungen des Haushalts';

  @override
  String get preventionHint =>
      'Impfungen und Vorsorgeuntersuchungen, die der Haushalt selbst benennt – es gibt keine vorbefüllte Liste.';

  @override
  String get preventionEmpty => 'Noch keine Vorsorge-Art angelegt.';

  @override
  String get preventionAdd => 'Art hinzufügen';

  @override
  String get preventionEdit => 'Art bearbeiten';

  @override
  String get preventionName => 'Name';

  @override
  String get preventionNameMissing => 'Bitte einen Namen angeben.';

  @override
  String get preventionKind => 'Kategorie';

  @override
  String get preventionKindVaccination => 'Impfung';

  @override
  String get preventionKindCheckup => 'Untersuchung';

  @override
  String get preventionInterval => 'Standard-Intervall';

  @override
  String get preventionUnit => 'Einheit';

  @override
  String get preventionMonths => 'Monate';

  @override
  String get preventionYears => 'Jahre';

  @override
  String get preventionIntervalHint =>
      'Leer lassen für einmalige Ereignisse ohne Wiederholung.';

  @override
  String get preventionIntervalInvalid =>
      'Intervall muss zwischen 1 Monat und 50 Jahren liegen.';

  @override
  String get preventionOneOff => 'Einmalig';

  @override
  String preventionEveryMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Alle $count Monate',
      one: 'Jeden Monat',
    );
    return '$_temp0';
  }

  @override
  String preventionEveryYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Alle $count Jahre',
      one: 'Jedes Jahr',
    );
    return '$_temp0';
  }

  @override
  String get preventionSaved => 'Vorsorge-Art gespeichert.';

  @override
  String get preventionDeleted => 'Vorsorge-Art gelöscht.';

  @override
  String get preventionGone => 'Diese Vorsorge-Art gibt es nicht mehr.';

  @override
  String get preventionDeleteTitle => 'Diese Vorsorge-Art wirklich löschen?';

  @override
  String get preventionDeleteDetail =>
      'Bestehende Einträge bleiben erhalten, verlieren aber ihre Verknüpfung zu dieser Art.';

  @override
  String get preventionNeedsAdmin =>
      'Vorsorge-Arten verwaltet ein Admin mit angemeldeter Verwaltung (Mehr → Verwaltung).';

  @override
  String get householdAreasNeedsAdmin =>
      'Die Bereiche des Haushalts schaltet ein Admin mit angemeldeter Verwaltung (Mehr → Verwaltung).';

  @override
  String get twoFactorOffText =>
      'Bei der Anmeldung fragt Yuvomi dann zusätzlich nach einem Code aus einer Authenticator-App, etwa Aegis oder Google Authenticator. Einschalten meldet alle anderen Geräte und Browser des Kontos ab; dieses Gerät bleibt angemeldet.';

  @override
  String get twoFactorSetUp => 'Einrichten';

  @override
  String get twoFactorStepApp =>
      '1. Verbinde Yuvomi mit deiner Authenticator-App.';

  @override
  String get twoFactorOpenApp => 'In Authenticator-App öffnen';

  @override
  String get twoFactorNoApp =>
      'Keine App auf diesem Gerät nimmt den Link an. Scanne den QR-Code mit einem anderen Gerät oder gib den Schlüssel von Hand ein.';

  @override
  String get twoFactorStepQr =>
      'Oder scanne diesen QR-Code mit einem anderen Gerät:';

  @override
  String get twoFactorQrLabel => 'QR-Code für die Authenticator-App';

  @override
  String get twoFactorStepKey => 'Oder gib diesen Schlüssel von Hand ein:';

  @override
  String get twoFactorCopyKey => 'Schlüssel kopieren';

  @override
  String get twoFactorStepCode =>
      '2. Gib den Code ein, den die App jetzt zeigt.';

  @override
  String get twoFactorCode => 'Code';

  @override
  String get twoFactorCodeOrRecovery =>
      'Code aus der App oder Wiederherstellungscode';

  @override
  String get twoFactorCodeMissing => 'Gib den Code ein.';

  @override
  String get twoFactorCodeWrong => 'Der Code stimmt nicht.';

  @override
  String get twoFactorEnable => 'Einschalten';

  @override
  String get twoFactorCodesTitle => 'Der zweite Faktor ist eingeschaltet.';

  @override
  String get twoFactorCodesNewTitle => 'Neue Wiederherstellungscodes';

  @override
  String get twoFactorCodesText =>
      'Bewahre diese Wiederherstellungscodes sicher auf, etwa in einem Passwortmanager. Jeder gilt einmal, wenn die Authenticator-App fehlt. Sie werden nur jetzt angezeigt.';

  @override
  String get twoFactorCodesShareSubject => 'Yuvomi: Wiederherstellungscodes';

  @override
  String get twoFactorCopied => 'Kopiert.';

  @override
  String get twoFactorCopyCodes => 'Kopieren';

  @override
  String get twoFactorShareCodes => 'Teilen';

  @override
  String get twoFactorShareNoApp =>
      'Auf diesem Gerät nimmt keine App den Text an.';

  @override
  String get twoFactorDone => 'Fertig';

  @override
  String get twoFactorLeaveTitle => 'Codes gesichert?';

  @override
  String get twoFactorLeaveText =>
      'Die Wiederherstellungscodes werden nicht noch einmal angezeigt.';

  @override
  String get twoFactorLeaveConfirm => 'Gesichert';

  @override
  String get twoFactorOn => 'Eingeschaltet';

  @override
  String twoFactorRemaining(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Noch $count Wiederherstellungscodes',
      one: 'Noch 1 Wiederherstellungscode',
      zero: 'Keine Wiederherstellungscodes mehr',
    );
    return '$_temp0';
  }

  @override
  String get twoFactorRenew => 'Neue Wiederherstellungscodes';

  @override
  String get twoFactorRenewText =>
      'Die bisherigen Codes gelten danach nicht mehr.';

  @override
  String get twoFactorRenewConfirm => 'Erneuern';

  @override
  String get twoFactorDisable => 'Abschalten';

  @override
  String get twoFactorDisableText =>
      'Bei der Anmeldung genügt danach wieder das Passwort.';

  @override
  String get twoFactorDisabled => 'Zweiter Faktor abgeschaltet.';

  @override
  String get twoFactorRequiredText =>
      'Der Haushalt verlangt den zweiten Faktor; abschalten geht nicht.';

  @override
  String get twoFactorStaleText =>
      'Der zweite Faktor hat sich inzwischen geändert. Die Seite zeigt jetzt den aktuellen Stand.';

  @override
  String get twoFactorDeviceLeftText =>
      'Der zweite Faktor ist eingeschaltet. Dabei hat der Server dieses Gerät abgemeldet, und es konnte sich nicht neu anmelden. Melde dich neu an, mit Passwort und Code aus der App; die Daten auf dem Gerät bleiben.';

  @override
  String get devicesTitle => 'Angemeldete Geräte';

  @override
  String get devicesHint =>
      'Telefone mit axTop Family, die mit deinem Konto angemeldet sind.';

  @override
  String get devicesEmpty => 'Noch kein Gerät angemeldet.';

  @override
  String get devicesCurrent => 'Dieses Gerät';

  @override
  String devicesLastUsed(String when) {
    return 'Zuletzt benutzt: $when';
  }

  @override
  String get devicesNeverUsed => 'Noch nicht benutzt';

  @override
  String get devicesRevoke => 'Abmelden';

  @override
  String devicesRevokeNamed(String name) {
    return '„$name“ abmelden';
  }

  @override
  String devicesRevokeConfirm(String name) {
    return '„$name“ abmelden?';
  }

  @override
  String get devicesRevokeDetail =>
      'Die App auf diesem Gerät wird abgemeldet. Um sie wieder zu nutzen, koppelst du das Gerät neu.';

  @override
  String devicesRevoked(String name) {
    return '„$name“ ist abgemeldet.';
  }

  @override
  String get devicesLoadError => 'Die Geräte ließen sich nicht laden.';

  @override
  String get devicesPair => 'Gerät koppeln';

  @override
  String get devicesPairText =>
      'Ein weiteres Telefon meldet sich mit einem Kopplungscode an, ohne Passwort.';

  @override
  String get devicesPairNeedsAdmin =>
      'Zum Koppeln melde zuerst die Verwaltung an (Mehr → Verwaltung).';

  @override
  String get devicesPairSteps =>
      'Tippe auf dem anderen Telefon in axTop Family auf „QR-Code scannen“ oder gib den Code dort unter „Kopplungscode“ ein.';

  @override
  String get devicesPairWarning =>
      'Dieser Code meldet ein Gerät als du an. Zeige ihn niemandem.';

  @override
  String get devicesPairQrAlt => 'QR-Code zum Koppeln';

  @override
  String get devicesPairCodeLabel => 'Kopplungscode';

  @override
  String get devicesPairNewCode => 'Neuer Code';

  @override
  String devicesPairValidUntil(String time) {
    return 'Gilt bis $time, nur einmal.';
  }

  @override
  String get devicesPairExpired =>
      'Der Code ist abgelaufen. Erzeuge einen neuen, wenn du ihn noch brauchst.';

  @override
  String get devicesPairNotMember =>
      'Nur Haushaltsmitglieder können ein Gerät anmelden.';

  @override
  String devicesPairJoined(String name, String platform) {
    return '„$name“ ($platform) hat sich gerade angemeldet. Warst du das nicht, melde es oben in der Liste ab.';
  }

  @override
  String get ownSettingsTitle => 'Eigene Einstellungen';

  @override
  String get ownSettingsDesign => 'Design';

  @override
  String get ownSettingsThemeSystem => 'System';

  @override
  String get ownSettingsThemeLight => 'Hell';

  @override
  String get ownSettingsThemeDark => 'Dunkel';

  @override
  String get ownSettingsLanguage => 'Sprache';

  @override
  String get ownSettingsLanguageSystem => 'Wie das System';

  @override
  String get ownSettingsDeviceHint =>
      'Design und Sprache gelten für die App auf diesem Gerät.';

  @override
  String get ownSettingsAreas => 'Bereiche in meiner Navigation';

  @override
  String get ownSettingsAreasHint =>
      'Ausgeblendete Bereiche verschwinden nur aus deiner Navigation: in der App aus „Mehr“ und der unteren Leiste, auf allen deinen Geräten und in der Web-App. Über Links bleiben sie erreichbar.';

  @override
  String get ownSettingsAreasEmpty => 'Kein Bereich lässt sich ausblenden.';

  @override
  String get areaOrderTitle => 'Reihenfolge der Bereiche';

  @override
  String get areaOrderHint =>
      'Zum Verschieben am Griff ziehen. Die Reihenfolge gilt in „Mehr“ und in deiner Navigation der Web-App, auf allen deinen Geräten; verschieben lässt sich nur innerhalb eines Abschnitts.';

  @override
  String get areaOrderPlan => 'Planen';

  @override
  String get areaOrderHousehold => 'Haushalt';

  @override
  String get areaOrderPeople => 'Menschen';

  @override
  String get areaOrderFinance => 'Finanzen';

  @override
  String get areaOrderKitchen => 'Küche';

  @override
  String get formatsTitle => 'Datum und Uhrzeit';

  @override
  String get formatsHint =>
      'Datums- und Zeitformat und der Wochenstart gelten für den ganzen Haushalt. Alle Mitglieder können sie ändern.';

  @override
  String get formatsDate => 'Datumsformat';

  @override
  String get formatsTime => 'Zeitformat';

  @override
  String get formatsWeekStart => 'Wochenstart';

  @override
  String formatsTime24(String example) {
    return '24 Stunden ($example)';
  }

  @override
  String formatsTime12(String example) {
    return 'AM/PM ($example)';
  }

  @override
  String get ownDefaultsEvents => 'Neue Termine';

  @override
  String get ownDefaultsEventsHint =>
      'Damit beginnt jeder neue Termin, den du anlegst, in der App und in der Web-App. Im Termin kannst du es ändern. Wie lang ein neuer Termin ist, stellt ein Admin unter „Mehr“ › „Verwaltung“ ein.';

  @override
  String get ownDefaultsAssignMe => 'Mir zuordnen';

  @override
  String get ownDefaultsAssignMeHint => 'Neue Termine nennen dich als Person.';

  @override
  String get accountErrorTooManyTries =>
      'Zu viele Versuche. Bitte warte eine Minute.';

  @override
  String get accountErrorLocked => 'Die Verwaltung ist gesperrt.';

  @override
  String get accountErrorSignedOut =>
      'Die Verwaltung ist nicht mehr angemeldet. Geh zurück und melde dich dort neu an.';

  @override
  String get accountErrorEnded =>
      'Der Server hat die Anmeldung der Verwaltung beendet. Geh zurück und melde dich dort neu an.';

  @override
  String get accountErrorEmailTaken =>
      'Diese E-Mail-Adresse gehört bereits zu einem anderen Konto.';

  @override
  String get accountErrorRefused => 'Der Server hat das abgelehnt.';

  @override
  String accountErrorRefusedDetail(String detail) {
    return 'Der Server hat das abgelehnt: $detail';
  }

  @override
  String get profileName => 'Name';

  @override
  String get profileNameMissing => 'Gib einen Namen ein.';

  @override
  String get profileUsername => 'Benutzername';

  @override
  String get profileUsernameHint => 'Lässt sich nicht ändern.';

  @override
  String get profilePicture => 'Profilbild';

  @override
  String get profilePictureRemove => 'Bild entfernen';

  @override
  String get profileGravatarUse => 'Gravatar übernehmen';

  @override
  String get profileGravatarFetching => 'Wird geholt …';

  @override
  String profileGravatarHint(String host, String email) {
    return 'Holt einmalig das Bild, das $host zu $email kennt, und speichert es als Profilbild. Zu $host gelangen nur ein Hash der Adresse und die IP des Servers.';
  }

  @override
  String profileGravatarHintUnnamed(String email) {
    return 'Holt einmalig das Bild, das der auf dem Server eingestellte Avatar-Dienst zu $email kennt, und speichert es als Profilbild. Zu diesem Dienst gelangen nur ein Hash der Adresse und die IP des Servers.';
  }

  @override
  String get profileGravatarNeedsEmail =>
      'Speichere zuerst deine E-Mail-Adresse, dann lässt sich dein Gravatar holen.';

  @override
  String get profileGravatarDone => 'Gravatar übernommen.';

  @override
  String get profileGravatarDisabled =>
      'Der Gravatar-Abruf ist auf diesem Server abgeschaltet.';

  @override
  String profileGravatarNotFound(String host) {
    return '$host hat kein Bild zu deiner Adresse.';
  }

  @override
  String profileGravatarUnreachable(String host) {
    return '$host war nicht erreichbar. Bitte später noch einmal versuchen.';
  }

  @override
  String profileGravatarTooLarge(String host) {
    return 'Das Bild bei $host ist zu groß.';
  }

  @override
  String profileGravatarNotImage(String host) {
    return '$host hat kein gültiges Bild geliefert.';
  }

  @override
  String get profileGravatarRateLimited =>
      'Zu viele Abrufe. Bitte in ein paar Minuten noch einmal versuchen.';

  @override
  String get profileGravatarStale =>
      'Dein Bild, deine Adresse oder dein Konto hat sich geändert, während das Bild geholt wurde. Es wurde nichts gespeichert.';

  @override
  String get profileGravatarNotMember =>
      'Nur Mitglieder des Haushalts können ein Gravatar holen.';

  @override
  String get profileColor => 'Farbe';

  @override
  String profileColorNumber(int number) {
    return 'Farbe $number';
  }

  @override
  String get profilePhone => 'Telefon';

  @override
  String get profileEmail => 'E-Mail';

  @override
  String get profileFollows =>
      'Name, Telefon und E-Mail übernimmt der Server in deinen Kontakt, den Geburtstag in die Geburtstage des Haushalts.';

  @override
  String get profileSaved => 'Profil gespeichert.';

  @override
  String get passwordCurrent => 'Aktuelles Passwort';

  @override
  String get passwordNew => 'Neues Passwort';

  @override
  String get passwordAgain => 'Neues Passwort wiederholen';

  @override
  String get passwordMissing => 'Bitte ausfüllen.';

  @override
  String get passwordTooShort => 'Mindestens 8 Zeichen.';

  @override
  String get passwordMismatch => 'Die Passwörter stimmen nicht überein.';

  @override
  String get passwordCurrentWrong => 'Das aktuelle Passwort stimmt nicht.';

  @override
  String get passwordHint =>
      'Der Server meldet danach alle anderen Geräte und Browser dieses Kontos ab. Diese App bleibt angemeldet.';

  @override
  String get passwordChanged => 'Passwort geändert.';

  @override
  String get passwordDeviceLeftTitle => 'Passwort geändert';

  @override
  String get passwordDeviceLeftText =>
      'Dieses Gerät konnte sich danach nicht neu anmelden. Melde dich mit dem neuen Passwort an. Was auf dem Gerät liegt, bleibt.';

  @override
  String get passwordDeviceLeftConfirm => 'Zur Anmeldung';

  @override
  String get calSyncTitle => 'Kalender-Synchronisation';

  @override
  String get calSyncEntryHint => 'CalDAV-Konten verbinden und Kalender wählen';

  @override
  String get calSyncNeedsAdmin =>
      'Die Kalender-Synchronisation verwaltet ein Admin mit angemeldeter Verwaltung (Mehr → Verwaltung).';

  @override
  String get caldavTitle => 'CalDAV Kalender';

  @override
  String get caldavHint =>
      'Verbinde mehrere CalDAV-Konten (iCloud, Nextcloud, Radicale, Baikal, etc.) und wähle, welche Kalender synchronisiert werden.';

  @override
  String get caldavEmpty =>
      'Noch keine CalDAV-Konten verbunden. Füge dein erstes Konto hinzu, um zu starten.';

  @override
  String get caldavAdd => 'CalDAV-Konto hinzufügen';

  @override
  String get caldavName => 'Kontoname';

  @override
  String get caldavNamePlaceholder => 'z.B. Mein Radicale, iCloud, Nextcloud';

  @override
  String get caldavUrl => 'CalDAV Server-URL';

  @override
  String get caldavUrlHint => 'Die Basis-URL deines CalDAV-Servers';

  @override
  String get caldavUrlPlaceholder => 'https://caldav.icloud.com';

  @override
  String get caldavUsername => 'Benutzername';

  @override
  String get caldavPassword => 'Passwort';

  @override
  String get caldavPasswordHint =>
      'Für iCloud: App-spezifisches Passwort von account.apple.com verwenden';

  @override
  String get caldavFieldsMissing => 'Bitte alle Pflichtfelder ausfüllen.';

  @override
  String get caldavAdded => 'CalDAV-Konto erfolgreich hinzugefügt';

  @override
  String get caldavRemoved => 'CalDAV-Konto entfernt';

  @override
  String get caldavConnected => 'Verbunden';

  @override
  String get caldavNotConnected => 'Nicht verbunden';

  @override
  String caldavLastSync(String value) {
    return 'Letzte Synchronisation: $value';
  }

  @override
  String get caldavNeverSynced => 'Noch nie synchronisiert';

  @override
  String get caldavSyncNow => 'Jetzt synchronisieren';

  @override
  String get caldavSynced => 'CalDAV-Synchronisation erfolgreich';

  @override
  String get caldavRefresh => 'Kalender aktualisieren';

  @override
  String get caldavRefreshed => 'Kalender aktualisiert';

  @override
  String get caldavDisconnect => 'Trennen';

  @override
  String get caldavReadOnly =>
      'Nur lesbar: neue Termine lassen sich hier nicht speichern';

  @override
  String caldavReadOnlyWaiting(int count) {
    return 'Nur lesbar: $count Termine, die hierher hochgeladen werden sollen, kommen nicht an';
  }

  @override
  String get caldavNoneEnabled =>
      'Noch ist kein Kalender aktiv. Wähle aus, welche in diesen Haushalt kommen sollen.';

  @override
  String caldavEnabledOfTotal(int enabled, int total) {
    return '$enabled von $total Kalendern aktiv';
  }

  @override
  String get caldavCalendarOn => 'Kalender aktiviert';

  @override
  String get caldavCalendarOff => 'Kalender deaktiviert';

  @override
  String caldavDisconnectTitle(String name) {
    return '„$name“ trennen?';
  }

  @override
  String get caldavDisconnectDetail =>
      'Die Kalenderauswahl dieses Kontos wird entfernt und der Abgleich endet sofort. Bereits importierte Termine bleiben in Yuvomi stehen, werden aber nicht mehr aktualisiert.';

  @override
  String caldavCleanupQuestion(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count synchronisierte Termine löschen?',
      one: '$count synchronisierten Termin löschen?',
    );
    return '$_temp0';
  }

  @override
  String get caldavCleanupDetail =>
      'Der Kalender ist jetzt abgewählt. Seine bereits übernommenen Termine kannst du behalten oder entfernen. Beim Anbieter ändert sich nichts, und ein erneutes Aktivieren holt sie zurück.';

  @override
  String get caldavKeep => 'Behalten';

  @override
  String caldavEventsRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Termine entfernt.',
      one: '$count Termin entfernt.',
    );
    return '$_temp0';
  }

  @override
  String caldavAccountCleanupQuestion(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Konto trennen und $count Termine löschen?',
      one: 'Konto trennen und $count Termin löschen?',
    );
    return '$_temp0';
  }

  @override
  String get caldavAccountCleanupDetail =>
      'Ohne das Löschen bleiben die übernommenen Termine ohne Kalenderzuordnung stehen.';

  @override
  String get caldavDuplicate =>
      'Ein Konto mit dieser Adresse und diesem Benutzernamen ist schon verbunden.';

  @override
  String get caldavNoCalendars =>
      'Verbunden, aber dieses Konto hat keine Kalender.';

  @override
  String caldavFailedDetail(String error) {
    return 'Verbindung fehlgeschlagen: $error';
  }

  @override
  String get caldavFailed => 'Verbindung zum CalDAV-Server fehlgeschlagen';

  @override
  String get caldavGone => 'Dieses Konto gibt es nicht mehr.';

  @override
  String get remSyncTitle => 'Erinnerungs-Synchronisation';

  @override
  String get remSyncEntryHint =>
      'Erinnerungslisten mit Aufgaben oder Einkauf abgleichen';

  @override
  String get remSyncNeedsAdmin =>
      'Die Erinnerungs-Synchronisation verwaltet ein Admin mit angemeldeter Verwaltung (Mehr → Verwaltung).';

  @override
  String get remHint =>
      'Erinnerungslisten jedes CalDAV-Servers (iCloud, Nextcloud, Radicale) werden mit Aufgaben oder Einkauf abgeglichen. Änderungen gehen in beide Richtungen.';

  @override
  String get remSyncNow => 'Erinnerungen synchronisieren';

  @override
  String get remSynced => 'Erinnerungen synchronisiert';

  @override
  String get remNoAccounts =>
      'Noch keine CalDAV-Konten verbunden. Ein Konto verbindest du unter „Kalender-Synchronisation“.';

  @override
  String get remTargetTasks => 'Aufgaben';

  @override
  String get remTargetShopping => 'Einkauf';

  @override
  String get remMapUpdated => 'Zuordnung aktualisiert';

  @override
  String get remListOn => 'Erinnerungsliste aktiviert';

  @override
  String get remListOff => 'Erinnerungsliste deaktiviert';

  @override
  String get remReadOnly =>
      'Nur lesbar: neue Einträge lassen sich hier nicht speichern';

  @override
  String remReadOnlyWaiting(int count) {
    return 'Nur lesbar: $count Einträge, die hierher hochgeladen werden sollen, kommen nicht an';
  }

  @override
  String remEnabledCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Erinnerungslisten aktiviert',
      one: '1 Erinnerungsliste aktiviert',
    );
    return '$_temp0';
  }

  @override
  String get remAppleNote =>
      'Apple Erinnerungen: Seit iOS 13 und macOS 10.15 veröffentlicht die Erinnerungen-App ihre Listen nicht mehr über CalDAV. iCloud zeigt hier nur noch Aufgabenlisten von davor; Listen aus der heutigen Erinnerungen-App bleiben unsichtbar. Das ist eine Einschränkung von Apple.';

  @override
  String get remEmpty =>
      'Dieser Server bietet keine Erinnerungslisten an. Lege eine auf dem Server an und aktualisiere die Suche.';

  @override
  String get remRefresh => 'Erinnerungslisten aktualisieren';

  @override
  String get remRefreshed => 'Erinnerungslisten aktualisiert';

  @override
  String get remAssignees => 'Standard-Zuweisung';

  @override
  String get remAssigneesNone => 'Keine';

  @override
  String get remAssigneesHint =>
      'Neu eingelesene Aufgaben werden automatisch diesen Personen zugewiesen.';

  @override
  String get remAssigneeUnknown =>
      'Diese Person gibt es nicht mehr. Lade die Seite neu.';

  @override
  String get remAssigneeNotTasks =>
      'Personen gibt es nur für Listen, die in Aufgaben landen.';

  @override
  String get calAssigneesHint =>
      'Neu synchronisierte Termine werden automatisch diesen Personen zugewiesen. Die erste bestimmt die Farbe.';

  @override
  String get calBackfillTitle => 'Zuweisung nachtragen';

  @override
  String get calBackfillDescription =>
      'Eine Standard-Zuweisung gilt nur für Termine, die nach dem Setzen übernommen werden. Hier lässt sie sich einmalig auf die schon übernommenen Termine aller Konten anwenden.';

  @override
  String get calBackfillDescriptionMore =>
      'Termine ohne Zuweisung bekommen sie direkt. Termine, die noch die Standard-Zuweisung eines anderen Kalenders tragen, stehen einzeln zur Auswahl. Jede andere Zuweisung bleibt unverändert.';

  @override
  String get calBackfillAction => 'Auf bestehende Termine anwenden';

  @override
  String calBackfillDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Termine zugewiesen.',
      one: '1 Termin zugewiesen.',
    );
    return '$_temp0';
  }

  @override
  String get calBackfillChanged =>
      'Seit der Zählung haben sich Termine geändert. Bitte noch einmal anwenden.';

  @override
  String get calBackfillNone =>
      'Es gibt keine Termine, auf die eine Standard-Zuweisung anzuwenden ist.';

  @override
  String calBackfillQuestion(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Termine ohne Zuweisung zuweisen?',
      one: '1 Termin ohne Zuweisung zuweisen?',
    );
    return '$_temp0';
  }

  @override
  String get calBackfillConfirm => 'Zuweisen';

  @override
  String get calBackfillDetail =>
      'Jeder Termin bekommt die Standard-Zuweisung seines Kalenders. Das trifft auch Termine, bei denen jemand die Zuweisung von Hand entfernt hat. Zurücknehmen lässt es sich nur Termin für Termin.';

  @override
  String calBackfillFillCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Termine ohne Zuweisung',
      one: '1 Termin ohne Zuweisung',
    );
    return '$_temp0';
  }

  @override
  String get calBackfillMovedTitle =>
      'Termine mit der Standard-Zuweisung eines anderen Kalenders';

  @override
  String get calBackfillMovedHint =>
      'Diese Termine tragen noch die Standard-Zuweisung eines anderen Kalenders desselben Kontos. Das kann ein verschobener Termin sein oder ein Kalender, dessen Standard-Zuweisung später geändert wurde. Umgestellt werden nur die ausgewählten Termine, die anderen bleiben, wie sie sind.';

  @override
  String calBackfillMovedPartial(int first, int last, int total) {
    return 'Termine $first bis $last von $total. „Zuweisen“ übernimmt die Auswahl auf dieser Seite, „Nächste anzeigen“ blättert ohne Übernehmen weiter. Nicht ausgewählte Termine bleiben unverändert.';
  }

  @override
  String get calBackfillMovedAll => 'Alle auswählen';

  @override
  String get calBackfillMovedNext => 'Nächste anzeigen';

  @override
  String calBackfillMovedChange(String from, String to) {
    return 'Von $from zu $to';
  }

  @override
  String get appleTitle => 'Apple Calendar (iCloud)';

  @override
  String get appleLegacy => 'Veraltet';

  @override
  String get appleLegacyHint =>
      'Die Apple-Synchronisation wird aus Kompatibilitätsgründen weiterhin unterstützt.';

  @override
  String appleConnectedLast(String date) {
    return 'Verbunden · Zuletzt: $date';
  }

  @override
  String get appleConfigured => 'Konfiguriert (via .env)';

  @override
  String appleConfiguredLast(String date) {
    return 'Konfiguriert (via .env) · Zuletzt: $date';
  }

  @override
  String appleLastError(String error) {
    return 'Letzter Lauf: $error';
  }

  @override
  String get appleConnect => 'Apple Calendar verbinden';

  @override
  String get appleConnectAction => 'Verbinden & testen';

  @override
  String get appleIdLabel => 'Apple-ID (E-Mail)';

  @override
  String get applePasswordLabel => 'App-spezifisches Passwort';

  @override
  String get applePasswordHint =>
      'Passwort unter account.apple.com → Anmelden und Sicherheit → App-spezifische Passwörter erstellen.';

  @override
  String get appleConnected => 'Apple Calendar verbunden.';

  @override
  String get appleSynced => 'Apple Calendar synchronisiert.';

  @override
  String get appleDisconnect => 'Verbindung trennen';

  @override
  String get appleDisconnectTitle => 'Apple Calendar-Verbindung trennen?';

  @override
  String get appleDisconnectDetail =>
      'Bereits importierte Termine bleiben in Yuvomi, das app-spezifische Passwort muss neu eingegeben werden. Sind die Zugangsdaten zusätzlich per Umgebungsvariable gesetzt, läuft der Abgleich weiter.';

  @override
  String get appleDisconnected => 'Apple Calendar getrennt.';

  @override
  String appleOrphanHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count übernommene Termine dieser Verbindung liegen noch in Yuvomi.',
      one: '$count übernommener Termin dieser Verbindung liegt noch in Yuvomi.',
    );
    return '$_temp0';
  }

  @override
  String get appleOrphanAction => 'Übernommene Termine entfernen';

  @override
  String appleOrphanQuestion(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count übernommene Termine löschen?',
      one: '$count übernommenen Termin löschen?',
    );
    return '$_temp0';
  }

  @override
  String get appleOrphanDetail =>
      'Die Verbindung ist getrennt - diese Termine erfasst kein Abgleich mehr. Beim Anbieter ändert sich nichts, ein erneutes Verbinden holt sie zurück.';

  @override
  String get appleUrlInvalid =>
      'Die Adresse muss mit http:// oder https:// beginnen.';

  @override
  String get appleNotConnected => 'Es ist kein Apple-Kalender verbunden.';

  @override
  String get googleTitle => 'Google Calendar';

  @override
  String get googleBadge => 'Anbieterspezifisch';

  @override
  String get googleReauth => 'Anmeldung abgelaufen - bitte neu verbinden';

  @override
  String get googleReconnect => 'Neu verbinden';

  @override
  String get googleNotConfigured =>
      'Nicht konfiguriert (fehlende .env-Variablen)';

  @override
  String get googleConnect => 'Mit Google verbinden';

  @override
  String get googleBrowserHint =>
      'Die Anmeldung bei Google läuft im Browser, in der Web-App. Danach zurück in die App wechseln.';

  @override
  String get googleSetupMissing =>
      'Für den Abgleich braucht Yuvomi einen eigenen Zugang bei Google. In der .env fehlt noch:';

  @override
  String get googleSetupWithout =>
      'Es geht auch ohne Google-Einrichtung: einen Google-Kalender über seine geheime iCal-Adresse abonnieren (nur lesen) oder ihn einmalig als .ics-Datei importieren.';

  @override
  String get googleSetupInWeb => 'Anleitung in der Web-App';

  @override
  String get googleDisconnectTitle => 'Google Calendar-Verbindung trennen?';

  @override
  String get googleDisconnectDetail =>
      'Bereits importierte Termine bleiben in Yuvomi, der Abgleich endet sofort. Noch nicht übertragene Löschungen verfallen dabei, und die Kalenderauswahl wird zurückgesetzt: nach erneutem Verbinden ist jeder Kalender wieder abgewählt.';

  @override
  String get googleSynced => 'Google Calendar synchronisiert.';

  @override
  String get googleDisconnected => 'Google Calendar getrennt.';

  @override
  String get googleCalendars => 'Synchronisierte Kalender';

  @override
  String get googleCalendarsHint =>
      'Wähle, welche Google-Kalender in Yuvomi angezeigt werden.';

  @override
  String get googleRoutingHint =>
      'Standard-Zuweisung: Termine aus einem Kalender bekommen die dort gewählten Personen, und ein neuer Termin, der genau diesen Personen zugewiesen ist, wird in diesem Kalender angelegt. Das gilt für Google- und CalDAV-Kalender, nicht für Apple oder Outlook.';

  @override
  String get googleCalendarOn => 'Kalender aktiviert';

  @override
  String get googleCalendarOff => 'Kalender deaktiviert';

  @override
  String get googleReadonly => 'Nur lesen';

  @override
  String get googleReadonlyHint =>
      'Yuvomi liest Ereignisse aus Google Calendar, schreibt aber keine zurück.';

  @override
  String get googleNoCalendars => 'Dieses Google-Konto hat keine Kalender.';

  @override
  String googleTickKept(String error) {
    return 'Die Auswahl ist gespeichert, der Abgleich danach scheiterte: $error';
  }

  @override
  String get eventSyncTarget => 'Sync-Ziel';

  @override
  String get eventSyncTargetLocal => 'Nur lokal speichern';

  @override
  String get eventSyncTargetHint =>
      'Wähle einen Kalender, mit dem dieser Termin synchronisiert wird.';

  @override
  String get eventSyncTargetGoogle => 'Google';

  @override
  String get eventSyncTargetCaldav => 'CalDAV';

  @override
  String get eventSyncTargetOutlook => 'Outlook';

  @override
  String get eventSyncTargetAmbiguous =>
      'Mehrere Kalender haben diese Person als Standard-Zuweisung. Wähle das Ziel selbst.';

  @override
  String eventSyncTargetSeveral(String target) {
    return 'Kein Kalender hat genau diese Personen als Standard-Zuweisung, darum wählt die Zuweisung keinen. Stattdessen gilt: $target.';
  }

  @override
  String get eventSyncTargetOutlookHint =>
      'Termine mit Outlook-Ziel werden einseitig nach Outlook übertragen. Yuvomi bleibt führend - Änderungen in Outlook werden überschrieben.';

  @override
  String get ownDefaultTarget => 'Standard-Kalender';

  @override
  String get ownDefaultTargetHint =>
      'Neue Termine werden diesem Kalender zugeordnet. Beim Anlegen kannst du jedes Mal ein anderes Ziel wählen.';

  @override
  String get ownDefaultTargetUnavailable =>
      'Zuletzt gewählter Kalender (nicht mehr verfügbar)';

  @override
  String get ownDefaultTargetOffline =>
      'Die Ziele lassen sich nur mit Verbindung zum Server laden.';

  @override
  String get outlookTitle => 'Outlook';

  @override
  String get outlookPushHint =>
      'Termine mit Outlook-Ziel werden einseitig nach Outlook übertragen. Yuvomi bleibt führend - Änderungen in Outlook werden überschrieben.';

  @override
  String get outlookConnect => 'Microsoft-Konto verbinden';

  @override
  String get outlookBrowserHint =>
      'Die Anmeldung bei Microsoft läuft im Browser, in der Web-App. Danach zurück in die App wechseln.';

  @override
  String get outlookAutoSyncCalendar => 'Auto-Sync-Zielkalender';

  @override
  String get outlookAutoSyncOff => 'Aus - Ziel pro Termin wählen';

  @override
  String get outlookAutoSyncHint =>
      'Empfehlung: Lege in Outlook einen eigenen Kalender an (z. B. „Yuvomi\") und wähle ihn als Auto-Sync-Ziel - alle für die gewählte Person sichtbaren Termine werden automatisch dorthin übertragen.';

  @override
  String get outlookOwner => 'Konto gehört zu';

  @override
  String get outlookOwnerNone => '- Person wählen -';

  @override
  String get outlookOverrides =>
      'Outlook kann Serien mit verknüpften Einzelausnahmen nicht synchronisieren. Deaktiviere ihren Zielkalender, damit sie lokal bearbeitbar bleiben. Du musst keine Einzelausnahmen löschen.';

  @override
  String get outlookDisconnectDetail =>
      'Die Verbindung wird entfernt. Bereits übertragene Termine bleiben in Outlook erhalten.';

  @override
  String get outlookCalendarsHint =>
      'Ein abgehakter Kalender steht beim Anlegen eines Termins unter „Sync-Ziel“ zur Wahl.';

  @override
  String get outlookNoCalendars =>
      'Noch keine Kalender gelesen. „Kalender aktualisieren“ fragt Microsoft.';

  @override
  String get outlookSynced => 'Outlook synchronisiert.';

  @override
  String get outlookDisconnected => 'Outlook getrennt.';

  @override
  String get outlookSaved => 'Gespeichert.';

  @override
  String get docStoreTitle => 'Dokumentenspeicher';

  @override
  String get docStoreEntryHint =>
      'Speicherort für neue Dokumentdateien festlegen.';

  @override
  String get docStoreDescription =>
      'Lege fest, wo neue Dokumente und Kalenderanhänge gespeichert werden.';

  @override
  String get docStoreSelected => 'Ausgewähltes Ziel';

  @override
  String get docStoreEffective => 'Tatsächliches Ziel';

  @override
  String get docStoreCount => 'Gespeicherte WebDAV-Dokumente';

  @override
  String get docStoreLastTest => 'Letzter Test';

  @override
  String get docStoreNeverTested => 'Noch nie getestet';

  @override
  String get docStoreLastError => 'Letzter Fehler';

  @override
  String get docStoreDriveCount => 'Gespeicherte Google-Drive-Dokumente';

  @override
  String get docStoreDatabase => 'Datenbank';

  @override
  String get docStoreNotConfigured => 'Nicht konfiguriert';

  @override
  String get docStoreEnabled => 'Neue Dokumentdateien auf WebDAV speichern';

  @override
  String get docStoreUrl => 'URL';

  @override
  String get docStoreUsername => 'Benutzername';

  @override
  String get docStorePassword => 'Passwort';

  @override
  String get docStorePasswordKeep => 'Unverändert lassen';

  @override
  String get docStorePath => 'Basispfad';

  @override
  String get docStoreTest => 'Verbindung testen';

  @override
  String get docStoreTestSuccess => 'Verbindung erfolgreich';

  @override
  String docStoreTestFailed(String error) {
    return 'Verbindung fehlgeschlagen: $error';
  }

  @override
  String docStoreChangeFailed(String error) {
    return 'Die Änderung wurde nicht übernommen: $error';
  }

  @override
  String get docStoreSaved => 'Gespeichert';

  @override
  String get docStoreDestination => 'Upload-Ziel';

  @override
  String get docStoreDestinationHint =>
      'Das Verbinden eines Anbieters aktiviert ihn nicht. Diese Auswahl gilt für zukünftige Uploads.';

  @override
  String get docStoreWebdavTitle => 'WebDAV';

  @override
  String get docStoreLocal => 'Lokal';

  @override
  String get docStoreLocalFolder => 'Lokaler Ordner';

  @override
  String get docStoreDriveTitle => 'Google Drive';

  @override
  String get docStoreDriveAccount => 'Konto';

  @override
  String get docStoreDriveFolder => 'Ordner';

  @override
  String get docStoreDriveConnect => 'Google Drive verbinden';

  @override
  String get docStoreDriveDescription =>
      'Speichert neue Dateien in einem privaten, von dieser App erstellten Ordner Yuvomi/Documents.';

  @override
  String get docStoreDrivePrivacy =>
      'Die Sichtbarkeitseinstellungen von Yuvomi steuern nur den Zugriff über Yuvomi. Jeder, der Zugriff auf den verbundenen Google-Drive-Ordner hat, kann alle dort gespeicherten Dateien sehen.';

  @override
  String get docStoreDriveSetupHint =>
      'Zum Verbinden brauchst du zuerst OAuth-Zugangsdaten: setze GOOGLE_DRIVE_CLIENT_ID und GOOGLE_DRIVE_CLIENT_SECRET (Installer → Erweitert → Google Drive) oder in deiner Umgebung.';

  @override
  String get docStoreDriveDisconnectConfirm =>
      'Google-Drive-Dokumentenspeicher trennen?';

  @override
  String get docStoreDriveDisconnectBlocked =>
      'Wähle ein anderes Ziel und entferne Drive-Dokumente vor dem Trennen.';

  @override
  String get docStoreEnvHint => 'Durch Umgebungsvariable gesteuert';

  @override
  String get docStoreBackupWarning =>
      'Datenbanksicherungen enthalten keine außerhalb der Datenbank gespeicherten Dateien.';

  @override
  String get docStoreConfirmExisting =>
      'Bestehende WebDAV-Dokumente müssen unter der neuen Konfiguration erreichbar sein. Änderung bestätigen?';

  @override
  String get docStoreLocalEnvManaged =>
      'Über die Umgebung konfiguriert (Host-Ordner-Mount).';

  @override
  String get docStoreOverride =>
      'Der über die Umgebung verwaltete lokale Ordner überschreibt das ausgewählte Ziel.';

  @override
  String get docStoreFailed =>
      'Der Dokumentenspeicher hat nicht geantwortet. Versuche es später noch einmal.';

  @override
  String get docStoreNeedsAdmin =>
      'Den Dokumentenspeicher verwaltet ein Admin mit angemeldeter Verwaltung (Mehr → Verwaltung).';

  @override
  String get docStoreUnreadable =>
      'Mit diesen Angaben lassen sich die vorhandenen Dokumente nicht lesen. Es bleibt beim alten Stand.';

  @override
  String get docStoreRequired =>
      'Solange Dokumente auf WebDAV liegen, müssen URL, Benutzername, Passwort und Basispfad eingetragen bleiben.';

  @override
  String get docStoreWebdavNotReady =>
      'WebDAV muss eingeschaltet und vollständig eingerichtet sein, solange es das Upload-Ziel ist.';

  @override
  String get docStoreDriveNotReady => 'Google Drive ist nicht verbunden.';

  @override
  String get docStorePrivateNetwork =>
      'Diese Adresse liegt im eigenen Netz. Das erlaubt der Server erst mit DOCUMENT_STORAGE_WEBDAV_ALLOW_PRIVATE_NETWORK=true in der .env.';

  @override
  String get docStoreUnresolved =>
      'Den Namen des WebDAV-Servers kennt der Server nicht.';

  @override
  String get docStoreInvalidUrl =>
      'Die URL muss mit http:// oder https:// beginnen und darf keine Zugangsdaten enthalten.';

  @override
  String get docStoreInvalidPath => 'Der Basispfad ist ungültig.';

  @override
  String get docStorePasswordSet => 'Ein Passwort ist gespeichert.';

  @override
  String get docStoreDriveDisconnected => 'Google Drive getrennt.';

  @override
  String get dmsTitle => 'DMS';

  @override
  String get dmsDescription =>
      'Verbinde Yuvomi mit einem Dokumentenverwaltungssystem (Paperless-ngx oder Papra), um Dokumente zu durchsuchen, zu verlinken und hochzuladen.';

  @override
  String get dmsProvider => 'Anbieter';

  @override
  String get dmsProviderPaperless => 'Paperless-ngx';

  @override
  String get dmsProviderPapra => 'Papra';

  @override
  String get dmsName => 'Anzeigename';

  @override
  String get dmsBaseUrl => 'Server-URL';

  @override
  String get dmsOrgId => 'Organisation-ID';

  @override
  String get dmsToken => 'API-Token';

  @override
  String get dmsAdd => 'DMS verbinden';

  @override
  String get dmsConnected => 'DMS-Verbindung hinzugefügt.';

  @override
  String get dmsTest => 'Verbindung testen';

  @override
  String get dmsTestOk => 'Verbindung erfolgreich.';

  @override
  String dmsTestFail(int status) {
    return 'Verbindung fehlgeschlagen ($status).';
  }

  @override
  String get dmsRemove => 'Entfernen';

  @override
  String get dmsRemoveConfirm =>
      'Diese DMS-Verbindung entfernen? Verlinkte Dokumente verlieren ihre Vorschau.';

  @override
  String get dmsRemoveConfirmDetail =>
      'Auch der Download geht verloren, und ein neu angelegtes Konto stellt die Verknüpfung nicht wieder her. Die Dateien selbst bleiben beim Anbieter unangetastet liegen.';

  @override
  String get dmsNone => 'Noch keine DMS-Verbindung eingerichtet.';

  @override
  String get dmsUrlInvalid =>
      'Die Server-URL muss mit http:// oder https:// beginnen.';

  @override
  String get dmsExists => 'Mit dieser Server-URL ist schon ein DMS verbunden.';

  @override
  String get dmsFieldsMissing => 'Bitte alle Pflichtfelder ausfüllen.';

  @override
  String get dmsGone => 'Dieses DMS-Konto gibt es nicht mehr.';

  @override
  String get dmsEntryHint => 'Paperless-ngx oder Papra verbinden';

  @override
  String get dmsNeedsAdmin =>
      'Die DMS-Verbindungen verwaltet ein Admin mit angemeldeter Verwaltung (Mehr → Verwaltung).';

  @override
  String get dmsRemoved => 'DMS-Verbindung entfernt.';

  @override
  String dmsLastCheck(String date) {
    return 'Zuletzt getestet: $date';
  }

  @override
  String get dmsNeverChecked => 'Noch nie getestet';

  @override
  String get carddavTitle => 'CardDAV Kontakte';

  @override
  String get carddavDescription =>
      'Verbinde mehrere CardDAV-Konten (iCloud, Nextcloud, Radicale, etc.) und synchronisiere deine Kontakte.';

  @override
  String get carddavAdd => 'CardDAV-Konto hinzufügen';

  @override
  String get carddavEdit => 'CardDAV-Konto bearbeiten';

  @override
  String get carddavEmpty =>
      'Noch keine CardDAV-Konten verbunden. Füge dein erstes Konto hinzu, um Kontakte zu synchronisieren.';

  @override
  String get carddavSynced => 'CardDAV-Synchronisation erfolgreich';

  @override
  String get carddavRefresh => 'Adressbücher aktualisieren';

  @override
  String get carddavRefreshed => 'Adressbücher aktualisiert';

  @override
  String get carddavBookOn => 'Adressbuch aktiviert';

  @override
  String get carddavBookOff => 'Adressbuch deaktiviert';

  @override
  String carddavBooksOfTotal(int enabled, int total) {
    return '$enabled von $total Adressbüchern aktiv';
  }

  @override
  String get carddavAllOn => 'Alle Adressbücher aktiviert';

  @override
  String get carddavAllOff => 'Alle Adressbücher deaktiviert';

  @override
  String get carddavNoneEnabled => 'Kein Adressbuch aktiviert';

  @override
  String get carddavDisconnectDetail =>
      'Die synchronisierten Kontakte bleiben erhalten, verlieren aber die CardDAV-Verknüpfung.';

  @override
  String get carddavRemoved => 'CardDAV-Konto entfernt';

  @override
  String get carddavNamePlaceholder => 'z.B. iCloud, Nextcloud';

  @override
  String get carddavUrl => 'CardDAV Server-URL';

  @override
  String get carddavUrlHint => 'Die Basis-URL deines CardDAV-Servers';

  @override
  String get carddavUrlPlaceholder => 'https://contacts.icloud.com';

  @override
  String get carddavPasswordKeep =>
      'Leer lassen, um das gespeicherte Passwort zu behalten.';

  @override
  String get carddavTrustHint =>
      'Die Zugangsdaten bleiben verschlüsselt auf deinem Server und werden nur an den angegebenen CardDAV-Server gesendet.';

  @override
  String get carddavUpdated => 'Konto aktualisiert';

  @override
  String get carddavAdded => 'CardDAV-Konto erfolgreich hinzugefügt';

  @override
  String get carddavPartlyFailed => 'Zuletzt mit Fehlern';

  @override
  String get carddavNotSynced => 'Noch nicht synchronisiert';

  @override
  String get carddavEnableAll => 'Alle aktivieren';

  @override
  String get carddavDisableAll => 'Alle deaktivieren';

  @override
  String get carddavDisconnect => 'Verbindung trennen';

  @override
  String get carddavEditAction => 'Bearbeiten';

  @override
  String get carddavPasswordRequired =>
      'Für einen anderen Server oder Benutzernamen braucht es das Passwort neu.';

  @override
  String get carddavFailed => 'Verbindung zum CardDAV-Server fehlgeschlagen';

  @override
  String get carddavEntryHint => 'Adressbücher verbinden und abgleichen';

  @override
  String get carddavNeedsAdmin =>
      'Die CardDAV-Konten verwaltet ein Admin mit angemeldeter Verwaltung (Mehr → Verwaltung).';

  @override
  String get carddavSyncFailed => 'CardDAV-Synchronisation fehlgeschlagen';

  @override
  String get recipeProvTitle => 'Rezeptdienste';

  @override
  String get recipeProvDescription =>
      'Rezepte einer selbst gehosteten Mealie- oder Tandoor-Instanz spiegeln. Die Quelle bleibt Quelle der Wahrheit - Rezepte sind hier nur lesbar und aktualisieren sich automatisch.';

  @override
  String get recipeProvAdd => 'Rezeptdienst hinzufügen';

  @override
  String get recipeProvEmpty => 'Noch kein Rezeptdienst verbunden.';

  @override
  String recipeProvLastError(String message) {
    return 'Letzter Sync-Fehler: $message';
  }

  @override
  String get recipeProvSyncFailed => 'Sync fehlgeschlagen.';

  @override
  String get recipeProvSynced => 'Rezepte synchronisiert.';

  @override
  String get recipeProvEditLink => 'Link-URL bearbeiten';

  @override
  String get recipeProvDisable => 'Deaktivieren';

  @override
  String get recipeProvEnable => 'Aktivieren';

  @override
  String recipeProvDeleteDetail(int count) {
    return 'Das entfernt auch $count gespiegelte Rezepte und löst ihre Verknüpfung zu Essensplan-Einträgen.';
  }

  @override
  String get recipeProvDeleted => 'Rezeptdienst-Konto gelöscht.';

  @override
  String get recipeProvExternalUrl => 'Öffentliche Link-URL (optional)';

  @override
  String recipeProvExternalUrlHint(String provider) {
    return 'Wird für die dir angezeigten „In $provider öffnen“-Links genutzt. Leer lassen, um die Server-URL oben zu verwenden - ist die aber Docker-intern oder sonst nicht öffentlich erreichbar, lassen sich die Links nicht öffnen, dann hier eine erreichbare Adresse eintragen.';
  }

  @override
  String get recipeProvUpdated => 'Rezeptdienst-Konto aktualisiert.';

  @override
  String get recipeProvService => 'Dienst';

  @override
  String get recipeProvName => 'Name';

  @override
  String get recipeProvUrl => 'Server-URL';

  @override
  String get recipeProvUrlHint =>
      'Die Adresse, die der Server zum Synchronisieren nutzt - kann eine Docker-interne oder LAN-only-URL sein.';

  @override
  String get recipeProvToken => 'API-Token';

  @override
  String get recipeProvTokenHintMealie =>
      'In Mealie unter Einstellungen → API-Tokens einen langlebigen Token erstellen.';

  @override
  String get recipeProvTokenHintTandoor =>
      'In Tandoor unter Einstellungen → API → Generieren einen langlebigen Token erstellen.';

  @override
  String get recipeProvAdded => 'Rezeptdienst-Konto hinzugefügt.';

  @override
  String get recipeProvNotConnected => 'Nicht verbunden';

  @override
  String get recipeProvDelete => 'Löschen';

  @override
  String get recipeProvErrGone =>
      'Dieses Rezeptdienst-Konto gibt es nicht mehr.';

  @override
  String get recipeProvErrUrl =>
      'Die Server-URL muss mit http:// oder https:// beginnen.';

  @override
  String get recipeProvErrExternalUrl =>
      'Die öffentliche Link-URL muss mit http:// oder https:// beginnen.';

  @override
  String get recipeProvErrPrivate =>
      'Die Server-URL zeigt auf ein privates oder lokales Netz. Um das zu erlauben, auf dem Server RECIPE_PROVIDER_ALLOW_PRIVATE_NETWORK=true setzen.';

  @override
  String get recipeProvErrConnection =>
      'Keine Verbindung zum Rezeptdienst. Server-URL und API-Token prüfen.';

  @override
  String get recipeProvErrExists =>
      'Für diese Server-URL gibt es schon ein Rezeptdienst-Konto.';

  @override
  String get recipeProvErrSyncAuth =>
      'Der Rezeptdienst lehnt den API-Token ab. Vielleicht ist er abgelaufen oder widerrufen.';

  @override
  String get recipeProvErrSyncWrongUrl =>
      'Unter der Server-URL antwortet kein Rezeptdienst. Die Adresse prüfen.';

  @override
  String recipeProvErrSyncStatus(int status) {
    return 'Der Rezeptdienst hat mit einem Fehler geantwortet (Status $status). Später erneut versuchen.';
  }

  @override
  String get recipeProvErrSyncTimeout =>
      'Der Rezeptdienst hat nicht rechtzeitig geantwortet. Später erneut versuchen.';

  @override
  String get recipeProvErrSyncUnreachable =>
      'Der Rezeptdienst ist nicht erreichbar. Server-URL prüfen und ob der Dienst läuft.';

  @override
  String get recipeProvErrSyncCertificate =>
      'Das Zertifikat des Rezeptdienstes wird nicht anerkannt, etwa weil es selbst signiert ist.';

  @override
  String get recipeProvErrSyncBadResponse =>
      'Die Antwort des Rezeptdienstes ließ sich nicht lesen oder war zu groß.';

  @override
  String get recipeProvErrSyncUnknown =>
      'Der Abgleich ist gescheitert. Die Ursache steht im Server-Log.';

  @override
  String get recipeProvDisabled => 'Deaktiviert';

  @override
  String get recipeProvEntryHint => 'Mealie oder Tandoor verbinden';

  @override
  String get recipeProvNeedsAdmin =>
      'Die Rezeptdienste verwaltet ein Admin mit angemeldeter Verwaltung (Mehr → Verwaltung).';

  @override
  String get dmsLinkTitle => 'Aus DMS verlinken';

  @override
  String get dmsPush => 'In DMS hochladen';

  @override
  String get dmsPushed =>
      'Dokument wurde zum DMS hinzugefügt und wird dort verarbeitet.';

  @override
  String get dmsSearchLabel => 'Im DMS suchen';

  @override
  String get dmsSearchFailed => 'Das DMS ist gerade nicht erreichbar.';

  @override
  String get dmsAsnHint =>
      'Tipp: „asn:123“ findet genau das Dokument mit dieser Archiv-Seriennummer (ASN). Eine bloße Zahl durchsucht zusätzlich Titel und Inhalt.';

  @override
  String get dmsAccount => 'DMS-Konto';

  @override
  String get dmsNoHits => 'Keine Treffer im DMS.';

  @override
  String get dmsLinkAction => 'Verlinken';

  @override
  String get dmsBadge => 'DMS';

  @override
  String get dmsBadgeGone => 'DMS nicht verfügbar';

  @override
  String get dmsAlreadyLinked => 'Dieses DMS-Dokument ist schon verknüpft.';

  @override
  String get dmsDocumentGone => 'Dieses Dokument gibt es im DMS nicht mehr.';

  @override
  String get dmsAlreadyStored => 'Dieses Dokument liegt schon in einem DMS.';

  @override
  String get dmsLinked => 'Aus DMS verlinkt.';

  @override
  String get dmsBadgeBody =>
      'Verlinkt aus einem Dokumentenverwaltungssystem; die Datei liegt dort.';

  @override
  String get dmsBadgeGoneBody =>
      'Die DMS-Verbindung wurde entfernt; die Datei lässt sich nicht mehr laden.';

  @override
  String get dmsPushWhere => 'In welches DMS?';

  @override
  String get dmsStorageFailed =>
      'Der Server konnte die Datei nicht lesen, um sie zu übergeben.';

  @override
  String get notifChTitle => 'Haushaltskanäle';

  @override
  String get notifChEntry =>
      'Erinnerungen zusätzlich über ntfy, Gotify, Webhook oder E-Mail';

  @override
  String get notifChIntro =>
      'Über diese Kanäle schickt der Server Erinnerungen des Haushalts zusätzlich hinaus.';

  @override
  String get notifChEmpty => 'Noch keine Haushaltskanäle eingerichtet.';

  @override
  String get notifChAdd => 'Kanal hinzufügen';

  @override
  String get notifChEditTitle => 'Kanal bearbeiten';

  @override
  String get notifChService => 'Anbieter';

  @override
  String get notifChName => 'Name';

  @override
  String get notifChEnabled => 'Aktiviert';

  @override
  String get notifChBaseUrl => 'Basis-URL';

  @override
  String get notifChWebhookUrl => 'Webhook-URL';

  @override
  String get notifChGotifyToken => 'Gotify App-Token';

  @override
  String get notifChGotifyPriority => 'Gotify-Priorität';

  @override
  String get notifChSecretKeep => 'Leer lassen, um das Secret beizubehalten';

  @override
  String get notifChNtfyTopic => 'ntfy Topic';

  @override
  String get notifChNtfyPriority => 'ntfy Priorität';

  @override
  String get notifChNtfyAuth => 'ntfy Anmeldung';

  @override
  String get notifChNtfyAuthNone => 'Keine';

  @override
  String get notifChNtfyAuthToken => 'Bearer-Token';

  @override
  String get notifChNtfyAuthBasic => 'Benutzername und Passwort';

  @override
  String get notifChNtfyToken => 'ntfy Token';

  @override
  String get notifChNtfyUsername => 'ntfy Benutzername';

  @override
  String get notifChNtfyPassword => 'ntfy Passwort';

  @override
  String get notifChWebhookToken => 'Bearer-Token (optional)';

  @override
  String get notifChWebhookTemplate => 'Payload-Vorlage (optional)';

  @override
  String notifChWebhookTemplateHint(String placeholders) {
    return 'Leer lassen sendet den Standard-Body von Yuvomi. Verfügbare Platzhalter: $placeholders.';
  }

  @override
  String get notifChEmailTo => 'Empfängeradresse';

  @override
  String get notifChEmailToHint =>
      'Eine Adresse je Kanal. Wer zwei Empfänger braucht, legt zwei Kanäle an.';

  @override
  String get notifChNoSmtp =>
      'SMTP ist noch nicht eingerichtet. Ohne SMTP-Zugang kann dieser Kanal nichts senden.';

  @override
  String get notifChTest => 'Test senden';

  @override
  String get notifChSave => 'Kanal speichern';

  @override
  String get notifChSaved => 'Kanal gespeichert.';

  @override
  String get notifChTestSent => 'Testbenachrichtigung gesendet.';

  @override
  String get notifChDeleteTitle => 'Diesen Benachrichtigungskanal löschen?';

  @override
  String get notifChDeleteDetail =>
      'Über diesen Kanal geht ab sofort keine Benachrichtigung mehr raus, auch keine dringende. Adresse und Zugangsdaten müssen für einen neuen Kanal neu eingegeben werden.';

  @override
  String get notifChDeleted => 'Kanal gelöscht.';

  @override
  String get notifChRefused =>
      'Benachrichtigungskanal konnte nicht gespeichert werden.';

  @override
  String get notifChNeedsAdmin =>
      'Die Haushaltskanäle verwaltet ein Admin mit angemeldeter Verwaltung (Mehr → Verwaltung).';

  @override
  String get notifChActive => 'Aktiv';

  @override
  String get notifChInactive => 'Deaktiviert';

  @override
  String get notifChPersonal => 'Persönlicher Kanal';

  @override
  String get notifChNeverTested => 'Noch nie getestet';

  @override
  String notifChTestedOk(String when) {
    return 'Zuletzt erfolgreich: $when';
  }

  @override
  String notifChTestedFailed(String when, String reason) {
    return 'Letzter Versuch fehlgeschlagen ($when): $reason';
  }

  @override
  String notifChTestFailed(String reason) {
    return 'Test fehlgeschlagen: $reason';
  }

  @override
  String get notifChErrAuth =>
      'Der Dienst hat die Anmeldung abgelehnt. Token oder Zugangsdaten prüfen.';

  @override
  String get notifChErrNotFound =>
      'Diese Adresse oder dieses Thema gibt es beim Dienst nicht.';

  @override
  String notifChErrStatus(String status) {
    return 'Der Dienst antwortete mit HTTP $status.';
  }

  @override
  String notifChErrUnreachable(String code) {
    return 'Der Dienst ist nicht erreichbar ($code).';
  }

  @override
  String get notifChErrTimeout => 'Der Mailserver hat zu lange gebraucht.';

  @override
  String get notifChErrTooLarge => 'Die Antwort des Dienstes war zu groß.';

  @override
  String get notifChErrUnknown => 'Die Nachricht kam nicht an.';

  @override
  String get notifChGone => 'Diesen Kanal gibt es nicht mehr.';

  @override
  String get notifChPersonalRefused =>
      'Einen persönlichen Kanal ändert nur seine Person; löschen geht.';

  @override
  String get notifChPrivateNetwork =>
      'Die Adresse liegt in einem privaten Netz. Das lässt der Server nur zu, wenn dort NOTIFICATION_ALLOW_PRIVATE_NETWORK=true gesetzt ist.';

  @override
  String get notifChNameMissing => 'Bitte einen Namen eingeben.';

  @override
  String get notifChUrlMissing => 'Bitte die URL eingeben.';

  @override
  String get notifChUrlInvalid =>
      'Die URL muss mit http:// oder https:// beginnen.';

  @override
  String get notifChTopicMissing => 'Bitte ein Topic eingeben.';

  @override
  String get notifChTokenMissing => 'Bitte das Token eingeben.';

  @override
  String get notifChLoginMissing => 'Bitte Benutzername und Passwort eingeben.';

  @override
  String get notifChAddressInvalid =>
      'Bitte eine gültige E-Mail-Adresse eingeben.';

  @override
  String notifChTemplatePlaceholder(String placeholders) {
    return 'Die Vorlage kennt nur diese Platzhalter: $placeholders.';
  }

  @override
  String get notifChTemplateInvalid =>
      'Mit Beispielwerten eingesetzt ergibt die Vorlage kein gültiges JSON.';

  @override
  String get smtpTitle => 'E-Mail (SMTP)';

  @override
  String get smtpEntry =>
      'SMTP-Zugang für Passwort-Zurücksetzen und Benachrichtigungen einrichten.';

  @override
  String get smtpPurpose =>
      'Ohne SMTP-Server verschickt Yuvomi keine Links zum Passwort-Zurücksetzen und keine Benachrichtigungen.';

  @override
  String get smtpConfigured =>
      'Eingerichtet: Der Server kann E-Mails verschicken.';

  @override
  String get smtpNotConfigured =>
      'Noch nicht eingerichtet: Es fehlen SMTP-Host oder Absender-Adresse.';

  @override
  String get smtpHost => 'SMTP-Host';

  @override
  String get smtpPort => 'Port';

  @override
  String get smtpSecurity => 'Verschlüsselung';

  @override
  String get smtpSecuritySsl => 'SSL/TLS';

  @override
  String get smtpSecurityStarttls => 'STARTTLS';

  @override
  String get smtpSecurityNone => 'Keine';

  @override
  String get smtpUser => 'Benutzername';

  @override
  String get smtpPassword => 'Passwort';

  @override
  String get smtpPasswordKeep =>
      'Leer lassen, um das gespeicherte Passwort beizubehalten.';

  @override
  String get smtpFromAddress => 'Absender-Adresse';

  @override
  String get smtpFromName => 'Absender-Name';

  @override
  String get smtpFromEnvironment => 'Durch Umgebungsvariable gesteuert';

  @override
  String get smtpTest => 'Verbindung testen';

  @override
  String get smtpSaved => 'Einstellungen gespeichert.';

  @override
  String get smtpTestSent => 'Testmail erfolgreich gesendet.';

  @override
  String get smtpTestNotConfigured =>
      'Trage zuerst SMTP-Host und Absender-Adresse ein.';

  @override
  String get smtpTestAuth =>
      'Der Server hat Benutzername oder Passwort abgelehnt.';

  @override
  String get smtpTestConnection =>
      'Der Server ist unter diesem Host und Port nicht erreichbar.';

  @override
  String get smtpTestTls =>
      'Die verschlüsselte Verbindung kam nicht zustande. Prüfe Verschlüsselung und Port.';

  @override
  String get smtpTestRejected =>
      'Der Server hat die Testmail nicht angenommen. Prüfe die Absender-Adresse.';

  @override
  String get smtpTestUnknown => 'Die Testmail konnte nicht gesendet werden.';

  @override
  String get smtpTestNoRecipient =>
      'Die Testmail geht an deine eigene E-Mail-Adresse, und die fehlt noch. Trage sie unter „Mein Profil“ ein.';

  @override
  String get smtpOpenProfile => 'Mein Profil öffnen';

  @override
  String smtpPortInvalid(int min, int max) {
    return 'Bitte einen Port von $min bis $max eingeben.';
  }

  @override
  String get smtpFromInvalid => 'Bitte eine gültige E-Mail-Adresse eingeben.';

  @override
  String get smtpRefused =>
      'Die E-Mail-Einstellungen konnten nicht gespeichert werden.';

  @override
  String get smtpNeedsAdmin =>
      'Den E-Mail-Versand richtet ein Admin mit angemeldeter Verwaltung ein (Mehr → Verwaltung).';

  @override
  String get notifChSetUpSmtp => 'SMTP einrichten';

  @override
  String get wallDispTitle => 'Wandtabletts';

  @override
  String get wallDispEntry =>
      'Ein Wandtablett anlegen, ein Gerät koppeln und seinen Zugang widerrufen.';

  @override
  String get wallDispLead =>
      'Ein Wandtablett bekommt ein eigenes Konto, das nur dieses Gerät benutzen kann. Es ist kein Familienmitglied, meldet sich nicht an und sieht nur, was für den Haushalt sichtbar ist.';

  @override
  String get wallDispMore =>
      'Seine Übersicht folgt der Vorgabe des Haushalts, sonst der Standardanordnung. Der Wand-Modus folgt ihr nicht: Er zeigt immer Uhrzeit, Tagesprogramm, wer heute dran ist und das Wetter.';

  @override
  String wallDispAreas(String areas) {
    return 'Es zeigt $areas.';
  }

  @override
  String get wallDispStepCode =>
      'Lege hier ein Wandtablett an und erzeuge einen Kopplungscode.';

  @override
  String get wallDispStepOpen =>
      'Öffne auf dem Tablett diese Adresse und tippe den Code dort ein:';

  @override
  String get wallDispEmpty => 'Noch kein Wandtablett angelegt.';

  @override
  String get wallDispCreate => 'Wandtablett anlegen';

  @override
  String get wallDispNameLabel => 'Name des Tablets';

  @override
  String get wallDispNameHint =>
      'Zum Beispiel „Küche“ oder „Flur“ - nur zur Unterscheidung in dieser Liste.';

  @override
  String get wallDispPaired => 'Gekoppelt';

  @override
  String get wallDispNotPaired => 'Noch nicht gekoppelt';

  @override
  String get wallDispDeviceUnnamed => 'Unbenanntes Gerät';

  @override
  String wallDispDeviceLastSeen(String when) {
    return 'Zuletzt gesehen: $when';
  }

  @override
  String get wallDispDeviceNeverSeen => 'Noch nie verbunden';

  @override
  String wallDispDeviceRevokedAt(String when) {
    return 'Widerrufen: $when';
  }

  @override
  String get wallDispRevoke => 'Widerrufen';

  @override
  String get wallDispRemoveDevice => 'Entfernen';

  @override
  String get wallDispRevokeConfirm => 'Zugang dieses Geräts beenden?';

  @override
  String get wallDispRevokeDetail =>
      'Das Tablet zeigt sofort nichts mehr. Zum Weiterbenutzen muss es neu gekoppelt werden.';

  @override
  String get wallDispRemoveDeviceConfirm => 'Eintrag dieses Geräts entfernen?';

  @override
  String get wallDispRemoveDeviceDetail =>
      'Der Eintrag verschwindet endgültig aus der Liste. Das lässt sich nicht rückgängig machen.';

  @override
  String get wallDispRemoveDeviceActive =>
      'Dieses Gerät ist noch gekoppelt. Widerrufe es zuerst.';

  @override
  String get wallDispScreensaverLabel => 'Foto-Bildschirmschoner zeigen';

  @override
  String get wallDispScreensaverHint =>
      'Wenn eine Weile niemand dieses Tablett berührt, zeigt es Fotos aus Immich über der Wandanzeige. Aus, bis du es hier einschaltest. Wirkt erst, wenn Immich verbunden ist.';

  @override
  String wallDispScreensaverOn(String name) {
    return '$name zeigt den Foto-Bildschirmschoner.';
  }

  @override
  String wallDispScreensaverOff(String name) {
    return '$name zeigt den Foto-Bildschirmschoner nicht mehr.';
  }

  @override
  String get wallDispIssueCode => 'Kopplungscode erzeugen';

  @override
  String get wallDispCodeLabel => 'Kopplungscode';

  @override
  String get wallDispCodeHint =>
      '15 Minuten gültig, gilt genau einmal. Öffne auf dem Tablet /pair und tippe ihn dort ein. Er wird nur jetzt angezeigt.';

  @override
  String get wallDispCopy => 'Kopieren';

  @override
  String get wallDispCodeCopied => 'Kopiert';

  @override
  String get wallDispClose => 'Schließen';

  @override
  String wallDispDeleteConfirm(String name) {
    return '„$name“ löschen?';
  }

  @override
  String get wallDispDeleteDetail =>
      'Das Konto und alle gekoppelten Geräte werden entfernt. Das lässt sich nicht rückgängig machen.';

  @override
  String get wallDispSettings => 'Geräte-Einstellungen';

  @override
  String get wallDispSettingsHint =>
      'Diese Auswahl gilt nur für dieses Tablett. Online übernimmt es Änderungen automatisch; Uhr und Bildfüllung gelten beim nächsten Start des Bildschirmschoners.';

  @override
  String get wallDispSettingsLocal =>
      'Hier noch nicht gespeichert. Bis zum Speichern behält das Tablett seine lokalen Einstellungen.';

  @override
  String get wallDispNightLabel => 'Nachtstunden';

  @override
  String get wallDispNightFrom => 'Abdunkeln ab';

  @override
  String get wallDispNightUntil => 'Abdunkeln bis';

  @override
  String wallDispHour(int hour) {
    return '$hour Uhr';
  }

  @override
  String get wallDispIdleLabel => 'Bildschirmschoner starten nach';

  @override
  String wallDispMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Minuten',
      one: '1 Minute',
    );
    return '$_temp0';
  }

  @override
  String get wallDispClockLabel => 'Uhrzeit im Bildschirmschoner anzeigen';

  @override
  String get wallDispCoverLabel => 'Foto füllt den Bildschirm';

  @override
  String wallDispSaved(String name) {
    return '„$name“ gespeichert.';
  }

  @override
  String wallDispCreated(String name) {
    return '„$name“ angelegt. Erzeuge jetzt einen Kopplungscode.';
  }

  @override
  String get wallDispRevoked => 'Zugang des Geräts beendet.';

  @override
  String get wallDispRemoved => 'Eintrag entfernt.';

  @override
  String wallDispDeleted(String name) {
    return '„$name“ gelöscht.';
  }

  @override
  String get wallDispGone => 'Dieses Wandtablett gibt es nicht mehr.';

  @override
  String get wallDispDeviceGone => 'Dieses Gerät gibt es nicht mehr.';

  @override
  String get wallDispRefused => 'Das hat der Server nicht angenommen.';

  @override
  String get wallDispNeedsAdmin =>
      'Die Wandtabletts verwaltet ein Admin mit angemeldeter Verwaltung (Mehr → Verwaltung).';

  @override
  String wallDispAreaList(String rest, String last) {
    return '$rest und $last';
  }

  @override
  String get taskVisibilityLabel => 'Sichtbarkeit';

  @override
  String get taskVisibilityAll => 'Alle Familienmitglieder';

  @override
  String get taskVisibilityAssignees => 'Nur Zugewiesene';

  @override
  String get taskVisibilityPrivate => 'Nur ich';

  @override
  String get taskVisibilityHint =>
      'Legt fest, wer diesen Eintrag in Yuvomi sieht.';

  @override
  String get taskVisibilityNobody =>
      'Ohne Zuweisung sieht diesen Eintrag nur du.';

  @override
  String get taskVisibilityPrivateAssigned =>
      'Diesen Eintrag sieht nur, wer ihn angelegt hat, die anderen Zugewiesenen nicht. Wähle „Nur Zugewiesene“, wenn sie ihn sehen sollen.';

  @override
  String get taskLockLabel => 'Bearbeiten sperren';

  @override
  String get taskLockHint =>
      'Nur du und Administratoren können diese Aufgabe ändern, archivieren oder löschen. Alle anderen dürfen sie weiterhin abhaken, kommentieren und sich selbst eintragen.';

  @override
  String get taskLockedBadge => 'Gesperrt';

  @override
  String get ownDefaultsTasks => 'Neue Aufgaben';

  @override
  String get ownDefaultsTasksHint =>
      'Damit beginnt jede neue Aufgabe, die du anlegst, in der App und in der Web-App. In der Aufgabe kannst du es ändern.';

  @override
  String get ownDefaultTaskVisibility => 'Standardsichtbarkeit';

  @override
  String get ownDefaultTaskLocked => 'Bearbeitung standardmäßig sperren';

  @override
  String get ownDefaultTaskLockedHint =>
      'Neue Aufgaben öffnen sich mit gesperrter Bearbeitung. Du kannst die Sperre beim Anlegen aufheben.';

  @override
  String get taskRepeatLabel => 'Wiederholung';

  @override
  String get taskRepeatNone => 'Keine Wiederholung';

  @override
  String taskRepeatFreq(String freq) {
    String _temp0 = intl.Intl.selectLogic(freq, {
      'daily': 'Täglich',
      'weekly': 'Wöchentlich',
      'monthly': 'Monatlich',
      'yearly': 'Jährlich',
      'other': 'Täglich',
    });
    return '$_temp0';
  }

  @override
  String get taskRepeatFreqLabel => 'Häufigkeit';

  @override
  String get taskRepeatEvery => 'Alle';

  @override
  String taskRepeatUnit(String freq, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Tage',
      one: 'Tag',
    );
    String _temp1 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Wochen',
      one: 'Woche',
    );
    String _temp2 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Monate',
      one: 'Monat',
    );
    String _temp3 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Jahre',
      one: 'Jahr',
    );
    String _temp4 = intl.Intl.selectLogic(freq, {
      'daily': '$_temp0',
      'weekly': '$_temp1',
      'monthly': '$_temp2',
      'yearly': '$_temp3',
      'other': '',
    });
    return '$_temp4';
  }

  @override
  String taskRepeatDay(String day) {
    String _temp0 = intl.Intl.selectLogic(day, {
      'MO': 'Mo',
      'TU': 'Di',
      'WE': 'Mi',
      'TH': 'Do',
      'FR': 'Fr',
      'SA': 'Sa',
      'SU': 'So',
      'other': '',
    });
    return '$_temp0';
  }

  @override
  String get taskRepeatOnDays => 'An diesen Tagen';

  @override
  String get taskRepeatLastDay => 'Am letzten Tag des Monats';

  @override
  String get taskRepeatLastDayHint =>
      'Diese Aufgabe bleibt am eingetragenen Datum fällig; erst der nächste Durchlauf fällt auf den Monatsletzten.';

  @override
  String get taskRepeatEnds => 'Endet';

  @override
  String get taskRepeatEndNever => 'Nie';

  @override
  String get taskRepeatEndOnDate => 'An Datum';

  @override
  String get taskRepeatUntil => 'Endet am';

  @override
  String get taskRepeatFromCompletion => 'Ab Erledigung wiederholen';

  @override
  String get taskRepeatFromCompletionHint =>
      'Das Intervall beginnt an dem Tag, an dem du die Aufgabe abhakst, nicht am Fälligkeitsdatum.';

  @override
  String get taskRepeatSummaryFromCompletion => 'ab Erledigung';

  @override
  String taskRepeatSummaryUntil(String date) {
    return 'bis $date';
  }

  @override
  String get taskRepeatForeign => 'Regel aus einer anderen App';

  @override
  String get taskRepeatForeignHint =>
      'Diese Wiederholung lässt sich in der App nicht ändern.';

  @override
  String get taskRepeatApply => 'Übernehmen';

  @override
  String get taskRepeatRemove => 'Wiederholung entfernen';

  @override
  String get taskRepeatIntervalInvalid => '1 bis 99';

  @override
  String get taskRotationLabel => 'Rotation';

  @override
  String get taskRotationNone => 'Ohne Rotation';

  @override
  String get taskRotationRoundRobin => 'Ablösung';

  @override
  String taskRotationSummary(String names) {
    return 'Ablösung: $names';
  }

  @override
  String taskRotationNext(String name) {
    return 'als nächstes: $name';
  }

  @override
  String get taskRotationPeople => 'Personen';

  @override
  String get taskRotationPoolHint =>
      'Mindestens zwei Personen. In dieser Reihenfolge geht die Aufgabe reihum.';

  @override
  String get taskRotationAdvancesHint =>
      'Hakt jemand anderes die Aufgabe ab, rückt die Rotation trotzdem weiter.';

  @override
  String get taskRotationNeedsPool =>
      'Rotation braucht mindestens zwei Personen.';

  @override
  String taskRotationMoveUp(String name) {
    return '$name nach oben verschieben';
  }

  @override
  String taskRotationMoveDown(String name) {
    return '$name nach unten verschieben';
  }

  @override
  String get taskRotationRemove => 'Rotation entfernen';

  @override
  String get taskCommentsLabel => 'Kommentare';

  @override
  String get taskCommentsEmpty => 'Noch keine Kommentare.';

  @override
  String get taskCommentsLoadError =>
      'Kommentare konnten nicht geladen werden.';

  @override
  String get taskCommentPlaceholder => 'Kommentar, @ zum Erwähnen';

  @override
  String get taskCommentSubmit => 'Kommentieren';

  @override
  String get taskCommentEdit => 'Kommentar bearbeiten';

  @override
  String get taskCommentDelete => 'Kommentar löschen';

  @override
  String get taskCommentDeleteConfirm => 'Diesen Kommentar löschen?';

  @override
  String get taskCommentDeleted => 'Kommentar gelöscht.';

  @override
  String taskCommentEdited(String when) {
    return '$when · bearbeitet';
  }

  @override
  String get taskCommentUnknownAuthor => 'Unbekannt';

  @override
  String get taskCommentGone => 'Diesen Kommentar gibt es nicht mehr.';

  @override
  String get taskCommentTaskGone =>
      'Die Aufgabe ist auf dem Server nicht mehr zu sehen.';

  @override
  String get taskCommentNotAllowed => 'Das geht nur bei eigenen Kommentaren.';

  @override
  String get taskCommentSignedOut =>
      'Die Anmeldung dieses Geräts wurde beendet.';

  @override
  String get taskTagsLabel => 'Tags';

  @override
  String get taskTagsPlaceholder => 'Tag hinzufügen';

  @override
  String get taskTagsHint =>
      'Mit Enter oder Komma bestätigen. Tags werden mit CalDAV-Aufgabenlisten abgeglichen.';

  @override
  String taskTagRemove(String tag) {
    return 'Tag $tag entfernen';
  }

  @override
  String taskTagsMore(int count) {
    return '+$count';
  }

  @override
  String get taskTagFilterEmpty => 'Keine Aufgabe trägt alle gewählten Tags.';

  @override
  String get taskTagFilterLabel => 'Nach Tags filtern';

  @override
  String get taskOrderChange => 'Reihenfolge ändern';

  @override
  String get taskOrderReset => 'Automatisch sortieren';

  @override
  String taskOrderResetDone(String group) {
    return '„$group“ ist wieder automatisch sortiert.';
  }

  @override
  String get taskOrderNotAllowed =>
      'Die Reihenfolge der Familie kannst du ansehen, aber nicht ändern.';

  @override
  String get taskOrderApply => 'Übernehmen';

  @override
  String get taskOrderHint =>
      'Am Griff halten und an den neuen Platz ziehen. Die Reihenfolge gilt für die ganze Familie.';

  @override
  String get taskOrderGone =>
      'Eine dieser Aufgaben gibt es nicht mehr. Schließe das Blatt und versuche es nach dem Abgleich noch einmal.';

  @override
  String taskOrderMove(String title) {
    return '$title verschieben';
  }

  @override
  String get taskSyncTargetLabel => 'Erinnerungsliste';

  @override
  String get taskSyncTargetLocal => 'Nur lokal speichern';

  @override
  String get taskSyncTargetHint =>
      'Wähle eine Erinnerungsliste, in die diese Aufgabe geschrieben wird.';

  @override
  String get taskSyncTargetMirrored =>
      'Diese Aufgabe wird bereits mit einer Erinnerungsliste abgeglichen. Die Liste lässt sich nachträglich nicht wechseln.';

  @override
  String get taskSyncTargetUnavailable =>
      'Zuletzt gewählte Liste (nicht mehr verfügbar)';

  @override
  String get ownTaskTarget => 'Standard-Erinnerungsliste';

  @override
  String get ownTaskTargetHint =>
      'Neue Aufgaben werden dieser Liste zugeordnet. Beim Anlegen kannst du jedes Mal ein anderes Ziel wählen.';

  @override
  String get ownTaskTargetUnavailable =>
      'Zuletzt gewählte Liste (nicht mehr verfügbar)';

  @override
  String get ownTaskTargetEmpty =>
      'Für Aufgaben ist noch keine Erinnerungsliste freigegeben. Welche Listen der Haushalt abgleicht, entscheidet ein Admin - bis dahin bleiben neue Aufgaben nur in Yuvomi.';

  @override
  String get ownTaskTargetOffline =>
      'Die Erinnerungslisten lassen sich nur mit Verbindung zum Server laden.';

  @override
  String get taskArchive => 'Aufgabe archivieren';

  @override
  String get taskArchivedDone => 'Aufgabe archiviert.';

  @override
  String get taskRestore => 'Aufgabe wiederherstellen';

  @override
  String get taskRestoredDone => 'Aufgabe wiederhergestellt.';

  @override
  String get taskArchivedAtLabel => 'Archiviert am';

  @override
  String get taskArchiveTitle => 'Archiviert';

  @override
  String get taskArchiveLoadError => 'Aufgaben konnten nicht geladen werden.';

  @override
  String get taskLoadErrorHint =>
      'Bitte prüfe die Verbindung und versuche es erneut.';

  @override
  String get taskArchiveEmpty => 'Im Archiv liegt nichts.';

  @override
  String get taskArchiveEmptyHint =>
      'Archivierte Aufgaben verschwinden aus der Liste und lassen sich hier wiederherstellen.';

  @override
  String get taskArchiveNotAllowed =>
      'Diese Aufgabe ist gesperrt. Nur wer sie angelegt hat, kann sie archivieren oder wiederherstellen.';

  @override
  String get taskArchiveGone => 'Diese Aufgabe gibt es nicht mehr.';

  @override
  String get taskHistoryTitle => 'Verlauf';

  @override
  String get taskHistoryPerson => 'Nach Person filtern';

  @override
  String get taskHistoryUnknownMember => 'Nicht mehr im Haushalt';

  @override
  String get taskHistoryViaSync => 'Per Synchronisierung';

  @override
  String get taskHistoryEmpty => 'Noch nichts aufgezeichnet';

  @override
  String get taskHistoryEmptyPerson => 'Von dieser Person nichts aufgezeichnet';

  @override
  String get taskHistoryEmptyDescription =>
      'Hier steht, wer wann welche Aufgabe erledigt hat.';

  @override
  String get taskHistoryEmptyHint =>
      'Aufgezeichnet wird ab jetzt - was vorher erledigt wurde, hat niemand mitgeschrieben.';

  @override
  String get taskHistoryLoadError => 'Verlauf konnte nicht geladen werden';

  @override
  String get taskHistoryLoadMore => 'Mehr anzeigen';

  @override
  String get taskHistorySeries => 'Zuletzt erledigt';

  @override
  String get taskHistorySeriesEmpty => 'Noch nie erledigt';

  @override
  String get taskHistorySeriesLoadError => 'Konnte nicht geladen werden';

  @override
  String taskHistoryTickedBy(String name) {
    return 'abgehakt von $name';
  }

  @override
  String get taskTagsManage => 'Tags verwalten';

  @override
  String get taskTagsManageHint =>
      'Umbenennen wirkt auf alle sichtbaren Aufgaben. Auf einen vorhandenen Tag umbenennen führt beide zusammen.';

  @override
  String get taskTagsNone => 'Noch keine Tags vergeben.';

  @override
  String taskTagUsage(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Aufgaben',
      one: '$count Aufgabe',
    );
    return '$_temp0';
  }

  @override
  String taskTagRename(String tag) {
    return 'Tag $tag umbenennen';
  }

  @override
  String taskTagRemoveEverywhere(String tag) {
    return 'Tag $tag überall entfernen';
  }

  @override
  String taskTagRemoveConfirm(int count, String tag) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$tag von $count Aufgaben entfernen?',
      one: '$tag von $count Aufgabe entfernen?',
    );
    return '$_temp0';
  }

  @override
  String taskTagsUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Aufgaben aktualisiert',
      one: '$count Aufgabe aktualisiert',
    );
    return '$_temp0';
  }

  @override
  String taskTagRemovedFrom(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Tag von $count Aufgaben entfernt',
      one: 'Tag von $count Aufgabe entfernt',
    );
    return '$_temp0';
  }

  @override
  String taskTagsSkippedLocked(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count gesperrte Aufgaben übersprungen.',
      one: '$count gesperrte Aufgabe übersprungen.',
    );
    return '$_temp0';
  }

  @override
  String get taskTagName => 'Name';

  @override
  String get taskTagsLoadError => 'Die Tags konnten nicht geladen werden.';

  @override
  String get taskTagGone => 'Diesen Tag trägt keine Aufgabe mehr.';

  @override
  String get taskTagNotAllowed =>
      'Tags verwalten darf nur, wer Aufgaben bearbeiten darf.';

  @override
  String get categoryManagerTitle => 'Kategorien verwalten';

  @override
  String get categoryManagerHint =>
      'Hinzufügen, umbenennen, sortieren oder löschen.';

  @override
  String get categoryManagerNew => 'Neue Kategorie';

  @override
  String get categoryManagerAdd => 'Hinzufügen';

  @override
  String get categoryManagerRenamePrompt => 'Neuer Name';

  @override
  String categoryManagerRenameNamed(String name) {
    return '$name umbenennen';
  }

  @override
  String categoryManagerDeleteNamed(String name) {
    return 'Kategorie $name löschen';
  }

  @override
  String categoryManagerDeleteConfirm(String name) {
    return 'Kategorie „$name“ löschen?';
  }

  @override
  String get taskCategoryDeleteDetail =>
      'Löschen geht nur, solange die Kategorie nirgends zugewiesen ist. Zugewiesene Einträge behalten also ihre Zuordnung, die Kategorie selbst kommt nicht zurück.';

  @override
  String get categoryManagerAdded => 'Kategorie hinzugefügt';

  @override
  String get categoryManagerRenamed => 'Kategorie umbenannt';

  @override
  String get categoryManagerDeleted => 'Kategorie gelöscht';

  @override
  String categoryManagerInUse(int count) {
    return 'Diese Kategorie wird noch verwendet ($count).';
  }

  @override
  String get categoryManagerLast =>
      'Die letzte Kategorie kann nicht gelöscht werden.';

  @override
  String get categoryManagerExists => 'Diese Kategorie existiert bereits.';

  @override
  String get categoryManagerGone => 'Diese Kategorie gibt es nicht mehr.';

  @override
  String get categoryManagerLoadError =>
      'Die Kategorien konnten nicht geladen werden.';

  @override
  String get taskCategoryNotAllowed =>
      'Kategorien verwalten darf nur, wer Aufgaben bearbeiten darf.';

  @override
  String get taskDocumentsTitle => 'Dokumente';

  @override
  String get taskDocumentsEmpty => 'Noch nichts angehängt';

  @override
  String get taskDocumentsLoadFailed =>
      'Dokumente konnten nicht geladen werden.';

  @override
  String taskDocumentRemove(String name) {
    return '$name entfernen';
  }

  @override
  String get taskDocumentsFolder => 'Aufgaben';

  @override
  String get taskDocumentUploadTitle => 'Datei hochladen';

  @override
  String get taskDocumentsAdd => 'Dokument anhängen';

  @override
  String taskDocumentUploadHint(String folder) {
    return 'Das Dokument liegt danach unter „Dokumente“ im Ordner „$folder“ und ist so sichtbar wie die Aufgabe.';
  }

  @override
  String get taskDocumentNoDocuments =>
      'Dokumente an Aufgaben gibt es nur mit Zugriff auf die Dokumente.';

  @override
  String get taskDocumentLocked =>
      'Diese Aufgabe ist gesperrt. Dokumente anhängen und entfernen kann nur, wer sie angelegt hat.';

  @override
  String get shoppingCategoryDeleteDetail =>
      'Artikel dieser Kategorie gehen nicht verloren, sie wandern in die erste verbleibende Kategorie. Die Zuordnung ist danach weg, die letzte Kategorie lässt sich nicht löschen.';

  @override
  String get shoppingCategoryNotAllowed =>
      'Kategorien verwalten darf nur, wer den Einkauf bearbeiten darf.';

  @override
  String get shoppingOrderHint =>
      'Am Griff halten und an den neuen Platz ziehen. Die Reihenfolge gilt für die ganze Familie; abgehakte Artikel bleiben dahinter.';

  @override
  String get shoppingOrderNotAllowed =>
      'Die Reihenfolge ändern darf nur, wer den Einkauf bearbeiten darf.';

  @override
  String get shoppingStoresTitle => 'Läden verwalten';

  @override
  String get shoppingStoresHint =>
      'Die Läden, in denen ihr einkauft. Ein Preis ohne Laden beantwortet nur die halbe Frage.';

  @override
  String get shoppingStoreNew => 'Neuer Laden';

  @override
  String shoppingStoreDeleteConfirm(String name) {
    return 'Laden „$name“ löschen?';
  }

  @override
  String get shoppingStoreDeleteDetail =>
      'Artikel dieses Ladens bleiben erhalten, ihr Preis bleibt stehen - nur die Ladenzuordnung ist danach leer. Eine Ersatzzuordnung gibt es hier nicht.';

  @override
  String get shoppingStoreAdded => 'Laden hinzugefügt';

  @override
  String get shoppingStoreRenamed => 'Laden umbenannt';

  @override
  String get shoppingStoreDeleted => 'Laden gelöscht';

  @override
  String shoppingStoreDeleteNamed(String name) {
    return 'Laden $name löschen';
  }

  @override
  String shoppingStoreRenameNamed(String name) {
    return 'Laden $name umbenennen';
  }

  @override
  String get shoppingStoreExists =>
      'Diesen Laden gibt es schon. Wähle einen anderen Namen.';

  @override
  String get shoppingStoreGone => 'Diesen Laden gibt es nicht mehr.';

  @override
  String get shoppingStoresLoadError =>
      'Die Läden konnten nicht geladen werden.';

  @override
  String get shoppingStoreNotAllowed =>
      'Läden verwalten darf nur, wer den Einkauf bearbeiten darf.';

  @override
  String get shoppingPriceLabel => 'Preis';

  @override
  String get shoppingStoreLabel => 'Laden';

  @override
  String get shoppingStoreNone => 'Kein Laden';

  @override
  String get shoppingStoreAddEntry => 'Neuer Laden …';

  @override
  String shoppingPriceInvalid(String example) {
    return 'Bitte nur Ziffern und ein Dezimaltrennzeichen eingeben, zum Beispiel $example';
  }

  @override
  String get shoppingLastPurchased => 'Zuletzt gekauft';

  @override
  String shoppingLastPurchasedLine(String price, String store, String date) {
    return '$price · $store · $date';
  }

  @override
  String shoppingLastPurchasedLineNoStore(String price, String date) {
    return '$price · $date';
  }

  @override
  String get shoppingDuplicateList => 'Liste duplizieren';

  @override
  String shoppingDuplicateTitle(String name) {
    return '„$name“ duplizieren';
  }

  @override
  String get shoppingDuplicateName => 'Name der neuen Liste';

  @override
  String shoppingDuplicateDefaultName(String name) {
    return '$name - Kopie';
  }

  @override
  String get shoppingDuplicateResetChecked => 'Häkchen zurücksetzen';

  @override
  String get shoppingDuplicateKeepQuantities => 'Mengen übernehmen';

  @override
  String get shoppingDuplicateKeepNotes => 'Notizen & Links übernehmen';

  @override
  String get shoppingDuplicateSubmit => 'Duplizieren';

  @override
  String get shoppingDuplicateError =>
      'Die Liste konnte nicht dupliziert werden.';

  @override
  String get shoppingNameRequired => 'Name ist erforderlich';

  @override
  String get shoppingSendList => 'Liste senden';

  @override
  String get shoppingSendTitle => 'Einkaufsliste senden';

  @override
  String shoppingSendDescription(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count offene Artikel gehen an das gewählte Mitglied.',
      one: '$count offener Artikel geht an das gewählte Mitglied.',
    );
    return '$_temp0';
  }

  @override
  String get shoppingSendRecipient => 'Empfänger';

  @override
  String get shoppingSendSnapshotHint =>
      'Gesendet wird der Stand von jetzt. Später Abgehaktes steht nicht in der E-Mail.';

  @override
  String get shoppingSendSubmit => 'Senden';

  @override
  String shoppingSendSent(String name) {
    return 'Einkaufsliste an $name gesendet.';
  }

  @override
  String get shoppingSendEmpty => 'Diese Liste hat keine offenen Artikel.';

  @override
  String get shoppingSendNoRecipients =>
      'Kein Haushaltsmitglied hat eine E-Mail-Adresse hinterlegt.';

  @override
  String get shoppingSendNoEmail =>
      'Dieses Mitglied hat keine E-Mail-Adresse hinterlegt.';

  @override
  String get shoppingSendSmtpMissing =>
      'SMTP ist noch nicht eingerichtet. Bitte zuerst in den Einstellungen einrichten.';

  @override
  String get shoppingSendError => 'Die Liste konnte nicht gesendet werden.';

  @override
  String get shoppingListActionNotAllowed =>
      'Das darf nur, wer den Einkauf bearbeiten darf.';

  @override
  String get shoppingRecipientsLoadError =>
      'Die Empfänger konnten nicht geladen werden.';

  @override
  String get iconPickerTitle => 'Symbol wählen';

  @override
  String get iconPickerSearchLabel => 'Symbol suchen';

  @override
  String get iconPickerSearchHint => 'Auf Englisch suchen, z. B. film';

  @override
  String get iconPickerNoResults => 'Kein Symbol gefunden.';

  @override
  String get iconPickerClear => 'Kein Symbol';

  @override
  String get scheduleTypeIcon => 'Symbol';

  @override
  String get scheduleTypeChooseIcon => 'Symbol wählen';

  @override
  String get eventIconGroupGeneral => 'Allgemein';

  @override
  String get eventIconCalendar => 'Kalender';

  @override
  String get eventIconAlarm => 'Alarm';

  @override
  String get eventIconClock => 'Uhr';

  @override
  String get eventIconBell => 'Erinnerung';

  @override
  String get eventIconLocation => 'Ort';

  @override
  String get eventIconStar => 'Favorit';

  @override
  String get eventIconFlag => 'Flagge';

  @override
  String get eventIconTarget => 'Ziel';

  @override
  String get eventIconFlame => 'Wichtig';

  @override
  String get eventIconGroupHealth => 'Gesundheit & Sport';

  @override
  String get eventIconTooth => 'Zahnarzt';

  @override
  String get eventIconHospital => 'Krankenhaus';

  @override
  String get eventIconDoctor => 'Arzt';

  @override
  String get eventIconVaccine => 'Impfung';

  @override
  String get eventIconMedicine => 'Medikament';

  @override
  String get eventIconBandage => 'Verband';

  @override
  String get eventIconHealth => 'Gesundheit';

  @override
  String get eventIconActivity => 'Aktivität';

  @override
  String get eventIconHaircut => 'Friseur';

  @override
  String get eventIconSports => 'Sport';

  @override
  String get eventIconTrophy => 'Wettbewerb';

  @override
  String get eventIconGroupTransport => 'Mobilität & Reise';

  @override
  String get eventIconCar => 'Auto';

  @override
  String get eventIconBus => 'Bus';

  @override
  String get eventIconTrain => 'Zug';

  @override
  String get eventIconPlane => 'Reise';

  @override
  String get eventIconFlight => 'Flug';

  @override
  String get eventIconFuel => 'Tanken';

  @override
  String get eventIconNavigation => 'Navigation';

  @override
  String get eventIconBike => 'Fahrrad';

  @override
  String get eventIconGroupWork => 'Arbeit & Bildung';

  @override
  String get eventIconWork => 'Arbeit';

  @override
  String get eventIconLaptop => 'Laptop';

  @override
  String get eventIconPresentation => 'Präsentation';

  @override
  String get eventIconSchool => 'Schule';

  @override
  String get eventIconEducation => 'Bildung';

  @override
  String get eventIconReading => 'Lesen';

  @override
  String get eventIconStudy => 'Lernen';

  @override
  String get eventIconCalculator => 'Rechner';

  @override
  String get eventIconGroupFood => 'Essen & Trinken';

  @override
  String get eventIconMeal => 'Mahlzeit';

  @override
  String get eventIconCooking => 'Kochen';

  @override
  String get eventIconCoffee => 'Kaffee';

  @override
  String get eventIconCake => 'Geburtstag';

  @override
  String get eventIconPizza => 'Pizza';

  @override
  String get eventIconWine => 'Wein';

  @override
  String get eventIconBeer => 'Bar';

  @override
  String get eventIconGroupShopping => 'Einkaufen & Finanzen';

  @override
  String get eventIconShopping => 'Einkaufen';

  @override
  String get eventIconGroceries => 'Lebensmittel';

  @override
  String get eventIconGift => 'Geschenk';

  @override
  String get eventIconCard => 'Karte';

  @override
  String get eventIconWallet => 'Geldbörse';

  @override
  String get eventIconSavings => 'Sparen';

  @override
  String get eventIconBank => 'Bank';

  @override
  String get eventIconGroupLeisure => 'Freizeit & Unterhaltung';

  @override
  String get eventIconMusic => 'Musik';

  @override
  String get eventIconMovie => 'Film';

  @override
  String get eventIconTicket => 'Ticket';

  @override
  String get eventIconGame => 'Spiel';

  @override
  String get eventIconPhoto => 'Foto';

  @override
  String get eventIconParty => 'Party';

  @override
  String get eventIconGroupFamily => 'Familie & Haustiere';

  @override
  String get eventIconFamily => 'Familie';

  @override
  String get eventIconBaby => 'Baby';

  @override
  String get eventIconDog => 'Hund';

  @override
  String get eventIconCat => 'Katze';

  @override
  String get eventIconPet => 'Haustier';

  @override
  String get eventIconGroupHome => 'Zuhause & Haushalt';

  @override
  String get eventIconHome => 'Zuhause';

  @override
  String get eventIconBuilding => 'Gebäude';

  @override
  String get eventIconRepair => 'Reparatur';

  @override
  String get eventIconMaintenance => 'Wartung';

  @override
  String get eventIconCleaning => 'Reinigung';

  @override
  String get eventIconFurniture => 'Möbel';

  @override
  String get eventIconLaundry => 'Wäsche';

  @override
  String get eventIconGroupNature => 'Natur & Sonstiges';

  @override
  String get eventIconLeaf => 'Natur';

  @override
  String get eventIconTree => 'Baum';

  @override
  String get eventIconFlower => 'Blume';

  @override
  String get eventIconSun => 'Tag';

  @override
  String get eventIconMoon => 'Nacht';

  @override
  String get eventIconWeather => 'Wetter';

  @override
  String get eventIconField => 'Symbol';

  @override
  String get eventColorField => 'Farbe';

  @override
  String get eventColorInherit => 'Farbe der zugewiesenen Person';

  @override
  String get eventColorInheritHint =>
      'Der Termin bekommt keine eigene Farbe und übernimmt die der zugewiesenen Person. Ist niemand zugewiesen, gilt die Farbe des Kalenders.';

  @override
  String get eventCountdownToggle => 'Auf der Übersicht herunterzählen';

  @override
  String get eventCountdownHint =>
      'Zeigt auf der Übersicht, wie lange es noch dauert, nur in Yuvomi, nicht bei deinem Kalenderanbieter.';

  @override
  String get eventCountdownDetail => 'Zählt auf der Übersicht herunter';

  @override
  String get appLockTitle => 'App-Sperre';

  @override
  String get appLockOff => 'Aus';

  @override
  String appLockAfterMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Nach $count Minuten im Hintergrund',
      one: 'Nach 1 Minute im Hintergrund',
    );
    return '$_temp0';
  }

  @override
  String get appLockAfterHour => 'Nach 1 Stunde im Hintergrund';

  @override
  String get appLockSwitch => 'App sperren';

  @override
  String get appLockSwitchHint =>
      'Fragt nach Fingerabdruck, Gesicht oder Gerätesperre, wenn die App neu startet oder länger im Hintergrund war.';

  @override
  String get appLockNoDeviceLock =>
      'Dafür braucht dieses Gerät eine Gerätesperre (PIN, Muster oder Passwort). Richte sie in den Einstellungen des Geräts ein.';

  @override
  String get appLockUnsupported =>
      'Auf diesem Gerät geht das nicht: Die App-Sperre braucht Android 11 oder neuer.';

  @override
  String get appLockTimeTitle => 'Sperren nach';

  @override
  String get appLockTimeHint =>
      'So lange darf die App im Hintergrund sein, ohne zu fragen. Nach einem Neustart fragt sie immer.';

  @override
  String get appLockStillShown =>
      'Benachrichtigungen und das Widget auf dem Startbildschirm zeigen weiter, was fällig ist.';

  @override
  String get appLockStillShownNoWidget =>
      'Benachrichtigungen zeigen weiter, was fällig ist.';

  @override
  String get appLockLocked => 'Die App ist gesperrt.';

  @override
  String get appLockUnlock => 'Entsperren';

  @override
  String get appLockPromptUnlock => 'App entsperren';

  @override
  String get appLockPromptOn => 'App-Sperre einschalten';

  @override
  String get appLockPromptOff => 'App-Sperre ausschalten';

  @override
  String get appLockLockout =>
      'Zu viele Versuche. Das Gerät lässt gerade niemanden hinein; versuche es später.';

  @override
  String get appLockUnavailable =>
      'Das Gerät konnte gerade nicht fragen. Versuche es noch einmal.';

  @override
  String get budgetIncome => 'Einnahmen';

  @override
  String get budgetExpenses => 'Ausgaben';

  @override
  String get budgetBalance => 'Saldo';

  @override
  String budgetPendingLine(int count, String amount) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count erwartete Buchungen: $amount',
      one: '1 erwartete Buchung: $amount',
    );
    return '$_temp0';
  }

  @override
  String get budgetScopeMine => 'Meine';

  @override
  String get budgetScopeHousehold => 'Haushalt';

  @override
  String get budgetPreviousMonth => 'Vorheriger Monat';

  @override
  String get budgetNextMonth => 'Nächster Monat';

  @override
  String get budgetThisMonth => 'Zum laufenden Monat';

  @override
  String get budgetAllCategories => 'Alle';

  @override
  String get budgetMonthEmpty => 'Keine Buchungen in diesem Monat.';

  @override
  String get budgetPrivate => 'Privat';

  @override
  String get budgetNoCategory => 'Ohne Kategorie';

  @override
  String get budgetExpected => 'Erwartet';

  @override
  String get budgetSeries => 'Serie';

  @override
  String get budgetSubscription => 'Abo';

  @override
  String get budgetTransfer => 'Umbuchung';

  @override
  String get budgetDetailDate => 'Datum';

  @override
  String get budgetDetailCategory => 'Kategorie';

  @override
  String get budgetDetailAccount => 'Konto';

  @override
  String get budgetDetailResponsible => 'Zuständig';

  @override
  String get budgetDetailCreator => 'Eingetragen von';

  @override
  String get budgetDetailVisibility => 'Sichtbar für';

  @override
  String get budgetVisibilityShared => 'Alle im Haushalt';

  @override
  String get budgetVisibilitySharedAmount =>
      'Andere sehen nur Datum und Betrag';

  @override
  String get budgetVisibilityPrivate => 'Nur ich';

  @override
  String get budgetAttachmentsHidden =>
      'Belege sieht dieses Konto nicht, weil es die Dokumente nicht lesen darf.';

  @override
  String budgetRepeatWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Alle $count Wochen',
      one: 'Jede Woche',
    );
    return '$_temp0';
  }

  @override
  String budgetRepeatMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Alle $count Monate',
      one: 'Jeden Monat',
    );
    return '$_temp0';
  }

  @override
  String budgetRepeatYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Alle $count Jahre',
      one: 'Jedes Jahr',
    );
    return '$_temp0';
  }

  @override
  String get budgetExpectedHint =>
      'Erwartet: Zählt in keiner Summe, bis sie gebucht ist.';

  @override
  String get budgetSubscriptionHint =>
      'Erwartete Zahlung eines Abos: Zählt in keiner Summe.';

  @override
  String get budgetHiddenHint =>
      'Von dieser Buchung siehst du nur Datum und Betrag.';

  @override
  String get budgetFailOffline =>
      'Das braucht Verbindung zum Server. Ohne Netz zeigt die App den laufenden Monat.';

  @override
  String get budgetFailUnanswered => 'Es kam keine Antwort vom Server.';

  @override
  String get budgetFailNoAccess => 'Dieses Konto darf das Budget nicht lesen.';

  @override
  String get budgetSearch => 'Suchen';

  @override
  String get budgetSearchHint => 'Titel in allen Monaten';

  @override
  String get budgetSearchEmpty => 'Keine Buchung gefunden.';

  @override
  String budgetSearchTruncated(int count) {
    return 'Gezeigt sind die neuesten $count Treffer.';
  }

  @override
  String get budgetStats => 'Auswertung';

  @override
  String get budgetRangeWeek => 'Woche';

  @override
  String get budgetRangeMonth => 'Monat';

  @override
  String get budgetRangeYear => 'Jahr';

  @override
  String get budgetEarlier => 'Früher';

  @override
  String get budgetLater => 'Später';

  @override
  String budgetCompared(String amount) {
    return 'Zeitraum davor: $amount';
  }

  @override
  String get budgetChart => 'Einnahmen und Ausgaben im Verlauf';

  @override
  String get budgetExpensesByCategory => 'Ausgaben nach Kategorie';

  @override
  String get budgetIncomeByCategory => 'Einnahmen nach Kategorie';

  @override
  String get budgetStatsEmpty => 'In diesem Zeitraum ist nichts gebucht.';

  @override
  String get budgetNew => 'Neue Buchung';

  @override
  String get budgetEdit => 'Bearbeiten';

  @override
  String get budgetExpense => 'Ausgabe';

  @override
  String get budgetIncomeOne => 'Einnahme';

  @override
  String get budgetAmount => 'Betrag';

  @override
  String get budgetTitle => 'Titel';

  @override
  String get budgetSubcategory => 'Unterkategorie';

  @override
  String get budgetNoAccount => 'Kein Konto';

  @override
  String get budgetOtherAccount => 'Ein Konto, das die App nicht zeigt';

  @override
  String get budgetRepeat => 'Wiederkehrend';

  @override
  String get budgetEvery => 'Alle';

  @override
  String get budgetWeeks => 'Wochen';

  @override
  String get budgetMonths => 'Monate';

  @override
  String get budgetYears => 'Jahre';

  @override
  String get budgetConfirmEach => 'Erst nach Bestätigung buchen';

  @override
  String get budgetConfirmEachHint =>
      'Jede Buchung der Serie steht als erwartet da und zählt erst, wenn du sie buchst.';

  @override
  String get budgetRhythmHint =>
      'Ein geänderter Rhythmus gilt ab heute für die ganze Serie.';

  @override
  String get budgetSeriesEndHint =>
      'Ohne Wiederholung endet die Serie. Was sie schon angelegt hat, bleibt.';

  @override
  String get budgetOccurrence => 'Teil einer Serie';

  @override
  String get budgetOccurrenceHint =>
      'Teil einer Serie. Den Rhythmus änderst du an ihrer ersten Buchung.';

  @override
  String get budgetScopeSave => 'Buchung einer Serie';

  @override
  String get budgetScopeEntry => 'Nur diese Buchung';

  @override
  String get budgetScopeComing => 'Alle künftigen Buchungen ändern';

  @override
  String get budgetScopeSaveNote =>
      'Änderungen gelten ab heute. Was schon gebucht ist, auch die erste Buchung, behält seine Werte. Nur die Sichtbarkeit gilt für die ganze Serie.';

  @override
  String get budgetScopeDelete => 'Buchung einer Serie löschen';

  @override
  String get budgetScopeWhole => 'Gesamte Serie löschen';

  @override
  String get budgetDeleteFirstHint =>
      'Das ist die erste Buchung der Serie. Hier beendet auch „Nur diese Buchung“ die Serie: Es kommen keine neuen hinzu, die schon angelegten bleiben als einzelne Buchungen.';

  @override
  String get budgetDeleteTitle => 'Buchung löschen?';

  @override
  String get budgetBook => 'Buchen';

  @override
  String get budgetBookTitle => 'Buchung bestätigen';

  @override
  String get budgetFaultTitle =>
      'Gib einen Titel mit höchstens 200 Zeichen ein.';

  @override
  String get budgetFaultAmount =>
      'Gib einen Betrag über null ein, mit höchstens zwei Stellen nach dem Komma.';

  @override
  String get budgetFaultCategory => 'Wähl eine Kategorie.';

  @override
  String get budgetFaultCount => 'Der Abstand liegt zwischen 1 und 99.';

  @override
  String get budgetWriteOffline =>
      'Ohne Verbindung zum Server geht das nicht. Deine Eingaben bleiben stehen.';

  @override
  String get budgetWriteReadOnly => 'Du darfst das Budget nur lesen.';

  @override
  String get budgetWriteNotOwner =>
      'Das ist nicht deine Buchung. Ändern kann sie nur, wer sie eingetragen hat.';

  @override
  String get budgetWriteGone => 'Die Buchung gibt es nicht mehr.';

  @override
  String get budgetWriteBooked => 'Die Buchung ist schon gebucht.';

  @override
  String get budgetWriteDate => 'Das Datum nimmt der Server nicht an.';

  @override
  String get budgetWriteStartTooEarly =>
      'Der Starttag kann nicht in einem Monat vor der ersten Buchung der Serie liegen.';

  @override
  String get budgetWriteCategory =>
      'Die Kategorie gibt es nicht mehr. Wähl eine andere.';

  @override
  String get budgetWriteAccount =>
      'Das Konto gibt es nicht mehr oder es passt nicht. Wähl ein anderes.';

  @override
  String get budgetWriteRefused => 'Der Server nimmt die Buchung so nicht an.';

  @override
  String get inventoryBookingAdd => 'Buchung hinzufügen';

  @override
  String get inventoryBookingLink => 'Buchung verknüpfen';

  @override
  String get inventoryBookingPick => 'Buchung auswählen';

  @override
  String get inventoryBookingNone =>
      'Keine gebuchten Buchungen in diesem Monat. Buchungen einer Serie verknüpft man über ihre erste Buchung.';

  @override
  String get inventoryBookingRole => 'Rolle';

  @override
  String get inventoryBookingsEmpty => 'Noch keine Buchung verknüpft.';

  @override
  String get inventoryBookingUnlink => 'Verknüpfung lösen';

  @override
  String inventoryBookingChosen(String title) {
    return 'Wird verknüpft: $title';
  }

  @override
  String get inventoryBookingPriceHint =>
      'Bleibt der Kaufpreis leer, übernimmt der Server den Betrag der Buchung.';

  @override
  String get inventoryFailBookingLinked =>
      'Diese Buchung ist mit dieser Rolle schon verknüpft.';

  @override
  String get inventoryBookingOffline =>
      'Buchungen verknüpfen geht nur mit Verbindung zum Server.';

  @override
  String get budgetAccounts => 'Konten';

  @override
  String get budgetNetWorth => 'Nettovermögen';

  @override
  String budgetNetWorthApprox(String date) {
    return 'Umgerechnet zu Kursen vom $date';
  }

  @override
  String get budgetNetWorthPerCurrency => 'Ohne Wechselkurs: Summe je Währung';

  @override
  String get budgetNetWorthNote => 'Alle aktiven Konten, Stand heute';

  @override
  String get budgetAccountsShowArchived => 'Archivierte anzeigen';

  @override
  String get budgetAccountsHideArchived => 'Archivierte ausblenden';

  @override
  String get budgetAccountArchived => 'Archiviert';

  @override
  String budgetAccountAvailable(String amount) {
    return 'Verfügbar $amount';
  }

  @override
  String get budgetAccountStartingBalance => 'Startsaldo';

  @override
  String get budgetAccountStartingHint =>
      'Kontostand zu Beginn. Kann negativ sein (z. B. Kreditkarte).';

  @override
  String get budgetAccountBank => 'Bank';

  @override
  String get budgetAccountLimit => 'Kreditrahmen';

  @override
  String get budgetAccountLimitHint =>
      'Der vereinbarte Rahmen der Karte. Daraus ergibt sich der noch verfügbare Betrag.';

  @override
  String get budgetAccountStatement => 'Buchungen anzeigen';

  @override
  String get budgetAccountNew => 'Neues Konto';

  @override
  String get budgetAccountEdit => 'Konto bearbeiten';

  @override
  String get budgetAccountName => 'Kontoname';

  @override
  String get budgetAccountNameHint => 'z. B. Girokonto';

  @override
  String get budgetAccountType => 'Kontotyp';

  @override
  String get budgetAccountArchive => 'Archivieren';

  @override
  String get budgetAccountRestore => 'Wiederherstellen';

  @override
  String get budgetAccountArchivedDone => 'Konto archiviert';

  @override
  String get budgetAccountRestoredDone => 'Konto wiederhergestellt';

  @override
  String budgetAccountDeleteTitle(String name) {
    return 'Konto „$name“ löschen?';
  }

  @override
  String budgetAccountDeleteEntries(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Die $count Buchungen bleiben, zählen danach aber',
      one: 'Die Buchung bleibt, zählt danach aber',
    );
    return '$_temp0 zu keinem Konto mehr. Kontostand und Kontotyp lassen sich nicht wiederherstellen.';
  }

  @override
  String get budgetAccountDeleteEmpty => 'An dem Konto hängt keine Buchung.';

  @override
  String budgetAccountDeleted(String name) {
    return 'Konto „$name“ gelöscht';
  }

  @override
  String get budgetAccountsEmpty => 'Noch keine Konten';

  @override
  String get budgetAccountsEmptyHint =>
      'Lege Konten wie Girokonto oder Sparkonto an, um deine Kontostände zu verfolgen.';

  @override
  String get budgetAccountFaultName =>
      'Gib dem Konto einen Namen mit höchstens 100 Zeichen.';

  @override
  String get budgetAccountFaultBalance =>
      'Gib den Startsaldo als Betrag ein, z. B. 1.250,00 oder -80.';

  @override
  String get budgetAccountFaultLimit =>
      'Der Kreditrahmen ist ein Betrag ab null.';

  @override
  String get budgetAccountHasTransfers =>
      'Das Konto hat Umbuchungen und lässt sich nicht löschen. Archiviere es stattdessen.';

  @override
  String get budgetAccountTypeChecking => 'Girokonto';

  @override
  String get budgetAccountTypeSavings => 'Sparkonto';

  @override
  String get budgetAccountTypeCash => 'Bargeld';

  @override
  String get budgetAccountTypeCredit => 'Kreditkarte';

  @override
  String get budgetAccountTypeInvestment => 'Investment';

  @override
  String get budgetAccountTypeOther => 'Sonstiges';

  @override
  String get budgetAccountGone => 'Das Konto gibt es nicht mehr.';

  @override
  String get budgetAccountStatementOffline =>
      'Der Kontoauszug braucht Verbindung zum Server.';

  @override
  String get budgetExport => 'Als CSV teilen';

  @override
  String get budgetExportOffline => 'Der Export braucht Verbindung zum Server.';

  @override
  String get budgetExportNoApp =>
      'Auf diesem Gerät nimmt keine App die Datei an.';

  @override
  String get budgetExportFailed => 'Der Monat ließ sich nicht weitergeben.';

  @override
  String budgetReceiptName(String title, String date) {
    return 'Beleg: $title ($date)';
  }

  @override
  String get budgetReceiptFolder => 'Belege';

  @override
  String get budgetReceiptsHint => 'Kassenbon oder Rechnung zu dieser Buchung.';

  @override
  String get budgetReceiptNoDocuments =>
      'Belege sind Dokumente, und dieses Konto darf die Dokumente nicht lesen.';

  @override
  String get budgetPlan => 'Plan';

  @override
  String get budgetPlanCategories => 'Kategorie-Budgets';

  @override
  String get budgetPlanAdd => 'Kategoriebudget festlegen';

  @override
  String get budgetPlanSavingsSet => 'Sparziel festlegen';

  @override
  String get budgetPlanSavingsSetHint =>
      'Monatliches Sparziel setzen und Fortschritt verfolgen';

  @override
  String get budgetPlanSavings => 'Sparziel';

  @override
  String get budgetPlanSavingsMet => 'Ziel erreicht';

  @override
  String get budgetPlanSavingsNegative => 'Diesen Monat im Minus';

  @override
  String budgetPlanSavingsShort(String amount) {
    return 'Noch $amount bis zum Ziel';
  }

  @override
  String get budgetPlanSavingsHint =>
      'Das Sparziel vergleicht die geplante Ersparnis mit Einnahmen minus Ausgaben dieses Monats.';

  @override
  String get budgetPlanEmpty => 'Noch keine Budgets';

  @override
  String get budgetPlanEmptyHint =>
      'Lege pro Kategorie ein monatliches Budget fest, um Ausgaben im Blick zu behalten.';

  @override
  String budgetPlanOverBy(String amount) {
    return '$amount über Budget';
  }

  @override
  String budgetPlanLeft(String amount) {
    return '$amount übrig';
  }

  @override
  String get budgetPlanAllSet => 'Alle Kategorien haben bereits ein Budget.';

  @override
  String get budgetPlanAmount => 'Monatlicher Betrag';

  @override
  String get budgetPlanSaved => 'Budget gespeichert';

  @override
  String get budgetPlanRemoved => 'Budget entfernt';

  @override
  String get budgetPlanHistoric =>
      'Gemessen an deinem aktuellen Plan. Yuvomi merkt sich nicht, was der Plan in einem früheren Monat war.';

  @override
  String budgetPlanOf(String actual, String planned) {
    return '$actual / $planned';
  }

  @override
  String get budgetPlanRemove => 'Entfernen';

  @override
  String get budgetPlanAmountInvalid => 'Der Betrag muss größer als null sein.';

  @override
  String get budgetPlanOffline => 'Der Plan braucht Verbindung zum Server.';

  @override
  String get budgetTransferFrom => 'Von Konto';

  @override
  String get budgetTransferTo => 'Auf Konto';

  @override
  String get budgetTransferChooseAccounts => 'Wähle zwei verschiedene Konten.';

  @override
  String get budgetTransferArchived =>
      'Wähle aktive Konten für eine Umbuchung.';

  @override
  String get budgetTransferCurrency =>
      'Wähle Konten mit derselben Währung. Währungsumrechnungen werden nicht unterstützt.';

  @override
  String budgetTransferTitle(String from, String to) {
    return 'Umbuchung $from → $to';
  }

  @override
  String budgetTransferTitleEmpty(String title) {
    return 'Ohne Titel: „$title“';
  }

  @override
  String get budgetTransferDeleteTitle =>
      'Beide Seiten dieser Umbuchung löschen?';

  @override
  String get budgetTransferDeleteDetail =>
      'Beide verknüpften Buchungen werden gelöscht und beide Kontostände neu berechnet.';

  @override
  String get budgetTransfers => 'Umbuchungen';

  @override
  String get budgetTransfersOut => 'Ausgang';

  @override
  String get budgetTransfersIn => 'Eingang';

  @override
  String budgetDetailTransfer(String from, String to) {
    return '$from → $to';
  }

  @override
  String get budgetReceiptsOffline =>
      'Belege anhängen und lösen geht nur mit Verbindung zum Server.';

  @override
  String get budgetCategories => 'Kategorien';

  @override
  String get budgetCategoriesHint =>
      'Tippe eine Kategorie an für ihre Unterkategorien. Ziehen sortiert.';

  @override
  String get budgetSubcategories => 'Unterkategorien';

  @override
  String get budgetSubcategoriesNone => 'Keine Unterkategorien';

  @override
  String get budgetSubcategoryNew => 'Neue Unterkategorie';

  @override
  String get budgetSubcategoryEdit => 'Unterkategorie ändern';

  @override
  String get budgetCategoryBuiltIn =>
      'Eine eingebaute Kategorie nennt der Server in der Sprache der App. Ein anderer Name käme nirgends an, deshalb lässt sie sich nicht umbenennen.';

  @override
  String get budgetSubcategoryBuiltIn =>
      'Eine eingebaute Unterkategorie nennt der Server in der Sprache der App. Ein anderer Name käme nirgends an, deshalb lässt sie sich nicht umbenennen.';

  @override
  String get budgetCategoryDeleteDetail =>
      'Löschen geht nur, solange die Kategorie nirgends zugewiesen ist, Buchungen behalten also ihre Zuordnung. Mit der Kategorie verschwinden aber alle ihre Unterkategorien.';

  @override
  String get budgetSubcategoryDeleteDetail =>
      'Löschen geht nur, solange die Unterkategorie nirgends zugewiesen ist. Zugeordnete Buchungen bleiben also unberührt, die Unterkategorie selbst kommt nicht zurück.';

  @override
  String budgetSubcategoryDeleteTitle(String name) {
    return 'Unterkategorie „$name“ löschen?';
  }

  @override
  String budgetSubcategoryInUse(int count) {
    return 'Diese Unterkategorie wird noch verwendet ($count).';
  }

  @override
  String get budgetSubcategoryLast =>
      'Die letzte Unterkategorie kann nicht gelöscht werden.';

  @override
  String get budgetSubcategoryExists =>
      'Diese Unterkategorie existiert bereits.';

  @override
  String get budgetLoans => 'Darlehen';

  @override
  String get budgetLoansEmpty => 'Noch keine Darlehen.';

  @override
  String get budgetLoansOffline =>
      'Die Darlehen brauchen Verbindung zum Server.';

  @override
  String get budgetLoanGone => 'Dieses Darlehen gibt es nicht mehr.';

  @override
  String get budgetLoanBorrowed => 'Aufgenommen';

  @override
  String get budgetLoanLent => 'Verliehen';

  @override
  String get budgetLoanRemainingPrincipal => 'Restschuld';

  @override
  String get budgetLoanOwedToYou => 'Steht dir noch zu';

  @override
  String get budgetLoanStillToPay => 'Noch zu zahlen';

  @override
  String get budgetLoanRemainingAmount => 'Offen';

  @override
  String budgetLoanRemainingOf(String total) {
    return 'von $total';
  }

  @override
  String get budgetLoanPaidAmount => 'Bezahlt';

  @override
  String get budgetLoanReceivedAmount => 'Zurückerhalten';

  @override
  String get budgetLoanPrincipalAmount => 'Kreditsumme';

  @override
  String get budgetLoanAmount => 'Gesamtbetrag';

  @override
  String get budgetLoanRemainingInstallments => 'Raten offen';

  @override
  String budgetLoanRemainingInstallmentsForecast(int forecast, int plan) {
    return '$forecast (Plan: $plan)';
  }

  @override
  String budgetLoanInstallmentMeta(int paid, int total) {
    return '$paid von $total Raten bezahlt';
  }

  @override
  String budgetLoanNextDue(String month) {
    return 'Nächste: $month';
  }

  @override
  String budgetLoanProjectedEnd(String month) {
    return 'Ende voraussichtlich: $month';
  }

  @override
  String get budgetLoanPaidStatus => 'Bezahlt';

  @override
  String get budgetLoanBookInstallment => 'Rate buchen';

  @override
  String get budgetLoanReceiveRepayment => 'Rückzahlung erhalten';

  @override
  String budgetLoanMonthlyRate(String amount) {
    return '$amount/Monat';
  }

  @override
  String budgetLoanRateFixed(String rate) {
    return '$rate fest';
  }

  @override
  String budgetLoanRateVariable(String rate) {
    return '$rate variabel';
  }

  @override
  String budgetLoanRateFixedThenVariable(
    String fixed,
    String until,
    String variable,
  ) {
    return '$fixed bis $until, danach $variable (Prognose)';
  }

  @override
  String get budgetLoanAccount => 'Konto für die Raten';

  @override
  String get budgetLoanStartMonth => 'Erster Fälligkeitsmonat';

  @override
  String get budgetLoanDueDay => 'Fälligkeitstag';

  @override
  String get budgetLoanInitialRepayment => 'Anfangstilgung % p. a.';

  @override
  String get budgetLoanInterestMode => 'Zinsmodell';

  @override
  String get budgetLoanNotes => 'Notizen';

  @override
  String budgetLoanRateInfo(
    String currency,
    String rate,
    String base,
    String amount,
  ) {
    return '1 $currency = $rate $base · Restschuld ≈ $amount';
  }

  @override
  String budgetLoanSummaryConverted(String currency) {
    return 'Darlehen in Fremdwährung sind mit ihrem festen Kurs in $currency umgerechnet.';
  }

  @override
  String get budgetLoanTransactions => 'Zahlungen';

  @override
  String budgetLoanInstallmentNumber(int number, int total) {
    return 'Rate $number von $total';
  }

  @override
  String get budgetLoanNoTransactions => 'Noch keine Zahlungen erfasst.';

  @override
  String get budgetLoanSeeded => 'Nachgetragen, nicht im Budget gebucht';

  @override
  String get budgetLoanDelete => 'Darlehen löschen';

  @override
  String budgetLoanDeleteConfirm(String title) {
    return 'Darlehen „$title“ löschen? Bereits im Budget verbuchte Zahlungen werden ebenfalls entfernt.';
  }

  @override
  String get budgetLoanDeleted => 'Darlehen gelöscht';

  @override
  String get budgetLoanPaymentDelete => 'Zahlung löschen';

  @override
  String get budgetLoanPaymentDeleteConfirm =>
      'Diese Darlehenszahlung löschen?';

  @override
  String get budgetLoanPaymentDeleted => 'Zahlung gelöscht';

  @override
  String budgetLoanPaymentAddedOn(String date) {
    return 'Zahlung erfasst zum $date';
  }

  @override
  String get budgetLoanAlreadyPaid =>
      'Diese Rate oder das Darlehen ist schon bezahlt.';

  @override
  String get budgetLoanPaymentRateUnavailable =>
      'Für die Währung des Kontos ist kein Wechselkurs bekannt. Wähle am Darlehen ein anderes Konto oder keins.';

  @override
  String get budgetLoanOpen => 'Darlehen öffnen';

  @override
  String get budgetLoanNextDueLabel => 'Nächste Rate';

  @override
  String get budgetSubscriptions => 'Abos';

  @override
  String get budgetSubscriptionsEmpty => 'Noch keine Abonnements';

  @override
  String get budgetSubscriptionsOffline =>
      'Die Abos brauchen Verbindung zum Server.';

  @override
  String get budgetSubscriptionsSearch => 'Abonnements durchsuchen';

  @override
  String get budgetSubscriptionsNoMatch => 'Kein Abo passt zum Filter.';

  @override
  String get budgetSubscriptionMonthlyCost => 'Monatliche Kosten';

  @override
  String get budgetSubscriptionRemainingBudget => 'Verbleibendes Budget';

  @override
  String get budgetSubscriptionOverBudget => 'Über Budget';

  @override
  String get budgetSubscriptionRatesUnavailable =>
      'Wechselkurse nicht verfügbar';

  @override
  String get budgetSubscriptionConversionUnavailable =>
      'Umrechnung nicht verfügbar';

  @override
  String budgetSubscriptionMonthlyEquivalent(String amount) {
    return '$amount pro Monat';
  }

  @override
  String get budgetSubscriptionAll => 'Alle';

  @override
  String get budgetSubscriptionActive => 'Aktiv';

  @override
  String get budgetSubscriptionDisabled => 'Deaktiviert';

  @override
  String get budgetSubscriptionCompleted => 'Abgeschlossen';

  @override
  String get budgetSubscriptionDueToday => 'Heute fällig';

  @override
  String get budgetSubscriptionDueTomorrow => 'Morgen fällig';

  @override
  String budgetSubscriptionDueInDays(int count) {
    return 'Fällig in $count Tagen';
  }

  @override
  String budgetSubscriptionOverdueDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Tage überfällig',
      one: '$count Tag überfällig',
    );
    return '$_temp0';
  }

  @override
  String budgetRepeatDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Alle $count Tage',
      one: 'Jeden Tag',
    );
    return '$_temp0';
  }

  @override
  String get budgetSubscriptionAmount => 'Betrag';

  @override
  String get budgetSubscriptionNextPayment => 'Nächste Zahlung';

  @override
  String get budgetSubscriptionEnd => 'Ende';

  @override
  String get budgetSubscriptionEndNever => 'Läuft unbegrenzt';

  @override
  String budgetSubscriptionEndsOn(String date) {
    return 'Endet am $date';
  }

  @override
  String budgetSubscriptionEndsAfter(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Noch $count Zahlungen',
      one: 'Noch $count Zahlung',
    );
    return '$_temp0';
  }

  @override
  String budgetSubscriptionCompletedOn(String date) {
    return 'Abgeschlossen am $date';
  }

  @override
  String get budgetSubscriptionReminder => 'Zahlungserinnerung';

  @override
  String budgetSubscriptionReminderDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Tage vorher',
      one: '$count Tag vorher',
    );
    return '$_temp0';
  }

  @override
  String get budgetSubscriptionNoReminder => 'Keine Erinnerung';

  @override
  String get budgetSubscriptionCategory => 'Kategorie';

  @override
  String get budgetSubscriptionUncategorized => 'Nicht kategorisiert';

  @override
  String get budgetSubscriptionPaymentMethod => 'Zahlungsart';

  @override
  String get budgetSubscriptionUnspecified => 'Nicht angegeben';

  @override
  String get budgetSubscriptionWebsite => 'Website';

  @override
  String get budgetSubscriptionUsername => 'Registriert unter';

  @override
  String get budgetSubscriptionDescription => 'Beschreibung';

  @override
  String get budgetSubscriptionNotes => 'Notizen';

  @override
  String budgetSubscriptionAccountArchived(String name) {
    return '$name archiviert - bucht ohne Konto';
  }

  @override
  String get budgetSubscriptionCatEntertainment => 'Unterhaltung';

  @override
  String get budgetSubscriptionCatProductivity => 'Produktivität';

  @override
  String get budgetSubscriptionCatUtilities => 'Versorgungsdienste';

  @override
  String get budgetSubscriptionCatHealth => 'Gesundheit';

  @override
  String get budgetSubscriptionCatEducation => 'Bildung';

  @override
  String get budgetSubscriptionCatOther => 'Sonstiges';

  @override
  String get budgetSubscriptionPayCreditCard => 'Kreditkarte';

  @override
  String get budgetSubscriptionPayDebitCard => 'Debitkarte';

  @override
  String get budgetSubscriptionPayPaypal => 'PayPal';

  @override
  String get budgetSubscriptionPayApplePay => 'Apple Pay';

  @override
  String get budgetSubscriptionPayGooglePay => 'Google Pay';

  @override
  String get budgetSubscriptionPayBankTransfer => 'Banküberweisung';

  @override
  String get budgetSubscriptionPayOther => 'Sonstiges';

  @override
  String get budgetActionOffline =>
      'Ohne Verbindung zum Server geht das nicht.';

  @override
  String get budgetLoanNew => 'Neues Darlehen';

  @override
  String get budgetLoanEdit => 'Darlehen bearbeiten';

  @override
  String get budgetLoanDirectionLabel => 'Art des Darlehens';

  @override
  String get budgetLoanDirectionLent => 'Verliehen (kommt zurück)';

  @override
  String get budgetLoanDirectionBorrowed => 'Aufgenommen (wird abbezahlt)';

  @override
  String get budgetLoanLenderLabel => 'Kreditgeber';

  @override
  String get budgetLoanBorrowerLabel => 'Person';

  @override
  String get budgetLoanLenderPlaceholder => 'z. B. Bank';

  @override
  String get budgetLoanBorrowerPlaceholder => 'z. B. Lais';

  @override
  String get budgetLoanTitleLabel => 'Darlehenstitel';

  @override
  String get budgetLoanTitlePlaceholder => 'z. B. Persönliches Darlehen';

  @override
  String get budgetLoanCurrencyLabel => 'Währung';

  @override
  String get budgetLoanExchangeRateLabel => 'Umrechnungskurs';

  @override
  String budgetLoanExchangeRateHint(String currency, String base) {
    return '1 $currency entspricht diesem Betrag in $base. Der Kurs bleibt fest und gilt für neu gebuchte Raten.';
  }

  @override
  String get budgetLoanInterestNone => 'Ohne Zinsen';

  @override
  String get budgetLoanInterestFixed => 'Fester Zins';

  @override
  String get budgetLoanInterestVariable => 'Variabler Zins';

  @override
  String get budgetLoanInterestFixedThenVariable => 'Fest, dann variabel';

  @override
  String get budgetLoanVariableRateLabel => 'Aktueller Zins % p. a.';

  @override
  String get budgetLoanFixedRateLabel => 'Sollzins % p. a.';

  @override
  String get budgetLoanFixedPeriodLabel => 'Zinsbindung (Monate)';

  @override
  String get budgetLoanFollowupRateLabel => 'Anschlusszins % p. a. (Prognose)';

  @override
  String get budgetLoanVariableHint =>
      'Ohne Zinsbindung: Rate und Laufzeit gelten für den aktuellen Zins und ändern sich mit ihm.';

  @override
  String budgetLoanPreviewSummary(String rate, String term, String interest) {
    return 'Rate $rate/Monat · Laufzeit $term · Zinsen gesamt $interest';
  }

  @override
  String budgetLoanTermYearsMonths(int years, int months) {
    return '$years J. $months Mon.';
  }

  @override
  String get budgetLoanInstallmentsLabel => 'Raten';

  @override
  String get budgetLoanDueDayHint =>
      'Optional: Tag im Monat, 1 bis 31. Als bezahlt markierte Raten werden dann auf diesen Tag gebucht statt auf heute. In kürzeren Monaten gilt der letzte Tag.';

  @override
  String get budgetLoanPaidInstallmentsLabel => 'Bereits gezahlte Raten';

  @override
  String get budgetLoanPaidInstallmentsHint =>
      'Für ein Darlehen, das schon läuft. Diese Raten werden nachgetragen, aber nicht ins Budget gebucht.';

  @override
  String get budgetLoanMoreDetails => 'Weitere Angaben';

  @override
  String get budgetLoanMoreDetailsHint => 'Titel, Konto, Währung und Notizen';

  @override
  String get budgetLoanSavedToast => 'Darlehen gespeichert';

  @override
  String get budgetLoanAddedToast => 'Darlehen hinzugefügt';

  @override
  String get budgetLoanTitleInvalid => 'Der Titel fehlt oder ist zu lang';

  @override
  String get budgetLoanBorrowerRequired => 'Person ist erforderlich';

  @override
  String get budgetLoanStartMonthRequired => 'Ersten Fälligkeitsmonat eingeben';

  @override
  String get budgetLoanNotesInvalid => 'Die Notizen sind zu lang';

  @override
  String get budgetLoanAmountInvalid => 'Gültigen Betrag eingeben';

  @override
  String get budgetLoanInstallmentsRequired => 'Anzahl der Raten eingeben';

  @override
  String budgetLoanInstallmentsRange(int max) {
    return 'Anzahl der Raten von 1 bis $max eingeben';
  }

  @override
  String get budgetLoanPrincipalRequired => 'Kreditsumme eingeben';

  @override
  String get budgetLoanRateRequired => 'Gültigen Zinssatz eingeben';

  @override
  String get budgetLoanRepaymentRequired => 'Anfangstilgung eingeben';

  @override
  String get budgetLoanFixedPeriodRequired => 'Zinsbindung in Monaten eingeben';

  @override
  String get budgetLoanPreviewInvalid =>
      'Mit diesen Werten tilgt das Darlehen nicht.';

  @override
  String budgetLoanTermTooLong(int max) {
    return 'Mit diesen Werten liefe das Darlehen länger als $max Monate.';
  }

  @override
  String get budgetLoanCurrencyInvalid => 'Bitte eine gültige Währung wählen';

  @override
  String get budgetLoanExchangeRateRequired =>
      'Bitte einen Umrechnungskurs größer als 0 angeben.';

  @override
  String get budgetLoanAccountNotFound =>
      'Dieses Konto gibt es nicht mehr. Bitte ein anderes wählen.';

  @override
  String get budgetLoanDueDayInvalid =>
      'Tag von 1 bis 31 eingeben oder leer lassen';

  @override
  String get budgetLoanPaidInstallmentsInvalid => 'Ganze Zahl ab 0 eingeben';

  @override
  String get budgetLoanPaidInstallmentsTooMany =>
      'Höchstens so viele Raten, wie das Darlehen hat';

  @override
  String budgetLoanPaidInstallmentsMax(int max) {
    return 'Höchstens $max, mehr Raten hat das Darlehen nicht';
  }

  @override
  String get budgetLoanTermBelowPaid =>
      'Das Darlehen hätte dann weniger Raten, als schon gezahlt sind';

  @override
  String get budgetLoanSaveFailed =>
      'Das Darlehen konnte nicht gespeichert werden. Bitte prüfe die Angaben.';

  @override
  String get budgetSubscriptionNew => 'Abonnement hinzufügen';

  @override
  String get budgetSubscriptionAddTitle => 'Neues Abonnement';

  @override
  String get budgetSubscriptionEditTitle => 'Abonnement bearbeiten';

  @override
  String get budgetSubscriptionNameLabel => 'Name';

  @override
  String get budgetSubscriptionBillingDetails => 'Abrechnungsdetails';

  @override
  String get budgetSubscriptionBillingCycle => 'Abrechnungszyklus';

  @override
  String get budgetSubscriptionCycleDays => 'Tage';

  @override
  String get budgetSubscriptionCurrency => 'Währung';

  @override
  String get budgetSubscriptionNextPaymentCompletedHint =>
      'Gilt erst, wenn du das Abo wieder ins Budget aufnimmst.';

  @override
  String get budgetSubscriptionAccountHint =>
      'Jede Zahlung des Abos wird auf dieses Konto gebucht. Eine einzelne Zahlung stellst du im Budget um.';

  @override
  String get budgetSubscriptionAccountArchivedHint =>
      'Dieses Konto ist archiviert. Das Abo bucht ohne Konto, bis du ein anderes wählst.';

  @override
  String budgetSubscriptionAccountArchivedOption(String name) {
    return '$name (archiviert)';
  }

  @override
  String get budgetSubscriptionRenewalDetails =>
      'Verlängerung und Erinnerungen';

  @override
  String get budgetSubscriptionReminderDaysLabel => 'Erinnerungstage';

  @override
  String get budgetSubscriptionEndOnDate => 'An einem Datum';

  @override
  String get budgetSubscriptionEndAfterCount => 'Nach Anzahl Zahlungen';

  @override
  String get budgetSubscriptionEndDateLabel => 'Enddatum';

  @override
  String get budgetSubscriptionEndCountLabel => 'Anzahl Zahlungen';

  @override
  String get budgetSubscriptionMoreDetailsHint =>
      'Kategorie, Zahlungsart, Farbe und Notizen';

  @override
  String get budgetSubscriptionOrganization => 'Organisation';

  @override
  String get budgetSubscriptionService => 'Dienstdetails';

  @override
  String get budgetSubscriptionVisibilityHintPrivate =>
      'Nur du siehst dieses Abonnement und seine Zahlungen.';

  @override
  String get budgetSubscriptionVisibilityHintShared =>
      'Alle im Haushalt sehen dieses Abonnement und seine Zahlungen.';

  @override
  String get budgetSubscriptionBrandColor => 'Markenfarbe';

  @override
  String get budgetSubscriptionColorStandard => 'Standardfarbe';

  @override
  String get budgetSubscriptionUsernameHint =>
      'E-Mail-Adresse oder Benutzername. Kein Passwortfeld - Yuvomi speichert keine Passwörter.';

  @override
  String get budgetSubscriptionEnabledLabel => 'Ins Budget aufnehmen';

  @override
  String get budgetSubscriptionEnabledHint =>
      'Aktive Abonnements werden in den Budgetausgaben berücksichtigt.';

  @override
  String get budgetSubscriptionAddedToast => 'Abonnement hinzugefügt.';

  @override
  String get budgetSubscriptionSavedToast => 'Abonnement gespeichert.';

  @override
  String get budgetSubscriptionFaultName =>
      'Gib einen Namen mit höchstens 200 Zeichen ein.';

  @override
  String budgetSubscriptionFaultAmount(int digits) {
    String _temp0 = intl.Intl.pluralLogic(
      digits,
      locale: localeName,
      other:
          'Gib einen Betrag ab 0 ein, mit höchstens $digits Stellen nach dem Komma.',
      one: 'Gib einen Betrag ab 0 ein, mit höchstens einer Stelle nach dem Komma.',
      zero: 'Gib einen Betrag ab 0 ohne Nachkommastellen ein.',
    );
    return '$_temp0';
  }

  @override
  String budgetSubscriptionFaultRange(int min, int max) {
    return 'Gib eine ganze Zahl von $min bis $max ein.';
  }

  @override
  String budgetSubscriptionFaultTooLong(int max) {
    return 'Höchstens $max Zeichen.';
  }

  @override
  String get budgetSubscriptionFaultNextPayment =>
      'Gib ein gültiges Zahlungsdatum ein.';

  @override
  String get budgetSubscriptionFaultEndDate => 'Wähl ein Enddatum.';

  @override
  String get budgetSubscriptionEndBeforeNextPayment =>
      'Das Enddatum darf nicht vor der nächsten Zahlung liegen.';

  @override
  String get budgetSubscriptionOccurrenceCountTooLow =>
      'Die Anzahl der Zahlungen muss größer sein als die der bereits geleisteten.';

  @override
  String get budgetSubscriptionCategoryGone =>
      'Die gewählte Kategorie gibt es nicht mehr.';

  @override
  String get budgetSubscriptionPaymentMethodGone =>
      'Die gewählte Zahlungsart gibt es nicht mehr.';

  @override
  String get budgetSubscriptionAccountGone =>
      'Das gewählte Konto gibt es nicht mehr.';

  @override
  String get budgetSubscriptionLogoMismatch =>
      'Der Inhalt der Datei passt nicht zu ihrem Bildtyp.';

  @override
  String get budgetSubscriptionGone => 'Dieses Abonnement gibt es nicht mehr.';

  @override
  String get budgetSubscriptionSaveFailed =>
      'Das Abonnement ließ sich nicht speichern.';

  @override
  String get budgetSubscriptionDelete => 'Abonnement löschen';

  @override
  String budgetSubscriptionDeleteConfirm(String name) {
    return '„$name“ löschen? Die erwartete Zahlung im Budget wird ebenfalls entfernt.';
  }

  @override
  String budgetSubscriptionDeleted(String name) {
    return '„$name“ gelöscht.';
  }

  @override
  String get budgetSubscriptionMarkRenewed => 'Als verlängert markieren';

  @override
  String budgetSubscriptionRenewedNamed(String name, String date) {
    return '„$name“ bezahlt - nächste Zahlung am $date.';
  }

  @override
  String budgetSubscriptionCompletedNamed(String name) {
    return '„$name“ bezahlt und abgeschlossen.';
  }

  @override
  String get budgetSubscriptionCompletedError =>
      'Dieses Abonnement ist abgeschlossen. Eine weitere Zahlung lässt sich erst buchen, wenn es wieder aktiv ist.';

  @override
  String get budgetSubscriptionUndoStale =>
      'Die Zahlung lässt sich nicht mehr zurücknehmen: das Abo wurde inzwischen geändert.';

  @override
  String get budgetSubscriptionManage =>
      'Kategorien und Zahlungsarten verwalten';

  @override
  String get budgetSubscriptionMetaTitle => 'Kategorien und Zahlungsarten';

  @override
  String get budgetSubscriptionPaymentMethods => 'Zahlungsarten';

  @override
  String get budgetSubscriptionNewMethod => 'Neue Zahlungsart';

  @override
  String get budgetSubscriptionEditCategory => 'Kategorie bearbeiten';

  @override
  String get budgetSubscriptionEditMethod => 'Zahlungsart bearbeiten';

  @override
  String get budgetSubscriptionMethodRenameTitle =>
      'Eingebaute Zahlungsart umbenennen?';

  @override
  String budgetSubscriptionMethodDeleteTitle(String name) {
    return 'Zahlungsart „$name“ löschen?';
  }

  @override
  String get budgetSubscriptionCategoryDeleteDetail =>
      'Eine verknüpfte Budget-Unterkategorie wird mitgelöscht, betroffene Buchungen stehen danach ohne sie da. Zugeordnete Abos bleiben erhalten und verlieren nur diese Kategorie.';

  @override
  String get budgetSubscriptionMethodDeleteDetail =>
      'Zugeordnete Abos bleiben vollständig erhalten, verlieren aber diese Zahlungsart und zeigen danach keine mehr an. Wiederherstellen lässt sie sich nicht.';

  @override
  String budgetSubscriptionMetaInUse(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Abos verlieren dadurch die Zuordnung.',
      one: '1 Abo verliert dadurch die Zuordnung.',
    );
    return '$_temp0';
  }

  @override
  String budgetSubscriptionMetaUsage(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Abos',
      one: '1 Abo',
      zero: 'Kein Abo',
    );
    return '$_temp0';
  }

  @override
  String get budgetSubscriptionCategoryExists =>
      'Eine Kategorie mit diesem Namen gibt es schon.';

  @override
  String get budgetSubscriptionMethodExists =>
      'Eine Zahlungsart mit diesem Namen gibt es schon.';

  @override
  String get budgetSubscriptionMetaCategoryGone =>
      'Diese Kategorie gibt es nicht mehr.';

  @override
  String get budgetSubscriptionMetaMethodGone =>
      'Diese Zahlungsart gibt es nicht mehr.';

  @override
  String get budgetSubscriptionMethodDeleted => 'Zahlungsart gelöscht';

  @override
  String get budgetSubscriptionMetaHint =>
      'Tippe einen Eintrag an, um ihn zu ändern. Ziehen sortiert.';

  @override
  String get budgetSubscriptionSettings => 'Abonnement-Einstellungen';

  @override
  String get budgetSubscriptionMonthlyBudget => 'Monatliches Abonnement-Budget';

  @override
  String get budgetSubscriptionBaseCurrency => 'Basiswährung';

  @override
  String get budgetSubscriptionBudgetHint => 'Leer heißt: kein Budget.';

  @override
  String get budgetSubscriptionSettingsSaved =>
      'Abonnement-Einstellungen gespeichert.';

  @override
  String get budgetSubscriptionLogo => 'Logo';

  @override
  String get budgetSubscriptionLogoUpload => 'Logo hochladen';

  @override
  String get budgetSubscriptionFindLogo => 'Logo finden';

  @override
  String get budgetSubscriptionLogoRemove => 'Logo entfernen';

  @override
  String get budgetSubscriptionLogoSearchTitle => 'Logo auswählen';

  @override
  String get budgetSubscriptionLogoSearchLabel => 'Website oder Dienstname';

  @override
  String get budgetSubscriptionLogoSearchPlaceholder =>
      'example.com oder Spotify';

  @override
  String get budgetSubscriptionSearchLogo => 'Suchen';

  @override
  String get budgetSubscriptionFindLogoHint =>
      'Durchsucht Website-Icons und öffentliche Website-Metadaten.';

  @override
  String get budgetSubscriptionLogoSearching => 'Logos werden gesucht...';

  @override
  String get budgetSubscriptionLogoSearchEmpty =>
      'Keine unterstützten Logos gefunden.';

  @override
  String get budgetSubscriptionLogoSearchError =>
      'Logos konnten nicht geladen werden.';

  @override
  String get budgetSubscriptionLogoFound => 'Logo gefunden.';

  @override
  String get budgetSubscriptionLogoTooLarge =>
      'Das Logo muss kleiner als 500 KB sein.';

  @override
  String get budgetSubscriptionLogoType =>
      'Bitte ein PNG-, JPEG- oder WebP-Bild verwenden.';

  @override
  String get budgetSubscriptionUseLogo => 'Dieses Logo verwenden';

  @override
  String get budgetSubscriptionLogoSourceWebsite => 'Von der Website';

  @override
  String get splitTitle => 'Gemeinsame Ausgaben';

  @override
  String get splitOffline =>
      'Gemeinsame Ausgaben brauchen Verbindung zum Server.';

  @override
  String get splitAllGroups => 'Alle Gruppen';

  @override
  String get splitYouAreOwed => 'Du bekommst';

  @override
  String get splitYouOwe => 'Du schuldest';

  @override
  String get splitBalanced => 'Ausgeglichen';

  @override
  String splitYouAreOwedInGroup(String group) {
    return '$group: Du bekommst';
  }

  @override
  String splitYouOweInGroup(String group) {
    return '$group: Du schuldest';
  }

  @override
  String splitBalancedInGroup(String group) {
    return '$group: Ausgeglichen';
  }

  @override
  String splitDebtYouOwe(String name) {
    return 'Du schuldest $name';
  }

  @override
  String splitDebtOwesYou(String name) {
    return '$name schuldet dir';
  }

  @override
  String splitDebtOwes(String from, String to) {
    return '$from schuldet $to';
  }

  @override
  String get splitBalances => 'Salden';

  @override
  String get splitSimplified => 'vereinfachte Schulden';

  @override
  String get splitRecentExpenses => 'Letzte Ausgaben';

  @override
  String get splitTotalsByMember => 'Bezahlt je Person';

  @override
  String get splitTotalsByMemberHint => 'Ausgelegt, darunter der eigene Anteil';

  @override
  String splitOwnShare(String amount) {
    return 'Eigener Anteil: $amount';
  }

  @override
  String get splitTotalsByCategory => 'Nach Kategorie';

  @override
  String get splitActivity => 'Aktivität';

  @override
  String get splitNoBalances => 'Alles ist ausgeglichen.';

  @override
  String get splitNoExpenses => 'Keine passenden Ausgaben.';

  @override
  String get splitNoActivity => 'Noch keine Aktivität.';

  @override
  String get splitEmptyGroupsTitle => 'Noch keine Ausgabengruppen';

  @override
  String get splitEmptyArchivedTitle => 'Nichts archiviert';

  @override
  String get splitGroupDefaultDescription =>
      'Gemeinsame Familienausgaben und Salden.';

  @override
  String get splitSystem => 'System';

  @override
  String get splitDate => 'Datum';

  @override
  String get splitCategory => 'Kategorie';

  @override
  String get splitMethod => 'Aufteilung';

  @override
  String get splitParticipants => 'Teilnehmende';

  @override
  String get splitNotes => 'Notizen';

  @override
  String get splitMembers => 'Mitglieder';

  @override
  String get splitStatusActive => 'Aktiv';

  @override
  String get splitStatusArchived => 'Archiviert';

  @override
  String get splitLoadMore => 'Mehr laden';

  @override
  String splitPaymentDetail(String payer, String payee, String amount) {
    return '$payer an $payee: $amount';
  }

  @override
  String get splitPaymentReversed => 'Storniert';

  @override
  String get splitExpenseDeleted => 'Gelöscht';

  @override
  String splitReceiptsAttached(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Belege angehängt',
      one: '$count Beleg angehängt',
    );
    return '$_temp0';
  }

  @override
  String get splitRoleAdmin => 'Admin';

  @override
  String get splitRoleGuest => 'Gast';

  @override
  String get splitMethodEqual => 'Gleich';

  @override
  String get splitMethodExact => 'Exakter Betrag';

  @override
  String get splitMethodPercentage => 'Prozent';

  @override
  String get splitMethodShares => 'Anteile';

  @override
  String splitMemberCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Mitglieder',
      one: '1 Mitglied',
    );
    return '$_temp0';
  }

  @override
  String get splitGroupGone => 'Diese Gruppe gibt es nicht mehr.';

  @override
  String splitPaidByName(String name) {
    return 'Bezahlt von: $name';
  }

  @override
  String get splitTypeHousehold => 'Haushalt';

  @override
  String get splitTypeCouple => 'Paar';

  @override
  String get splitTypeTravel => 'Reise';

  @override
  String get splitTypeEvent => 'Event';

  @override
  String get splitTypeShopping => 'Einkaufen';

  @override
  String get splitTypeGeneral => 'Allgemein';

  @override
  String get splitActGroupCreated => 'Gruppe erstellt';

  @override
  String get splitActGroupUpdated => 'Gruppe aktualisiert';

  @override
  String get splitActGroupArchived => 'Gruppe archiviert';

  @override
  String get splitActGroupUnarchived => 'Gruppe wiederhergestellt';

  @override
  String get splitActMemberAdded => 'Mitglied hinzugefügt';

  @override
  String get splitActMemberRemoved => 'Mitglied entfernt';

  @override
  String get splitActGuestCreated => 'Gast erstellt';

  @override
  String get splitActExpenseCreated => 'Ausgabe erstellt';

  @override
  String get splitActExpenseEdited => 'Ausgabe bearbeitet';

  @override
  String get splitActExpenseDeleted => 'Ausgabe gelöscht';

  @override
  String get splitActCommentAdded => 'Kommentar hinzugefügt';

  @override
  String get splitActPaymentRegistered => 'Zahlung eingetragen';

  @override
  String get splitActRecurringCreated => 'Wiederkehrende Ausgabe erstellt';

  @override
  String get splitActRecurringPaused => 'Wiederkehrende Ausgabe pausiert';

  @override
  String get splitActRecurringAutoPaused =>
      'Wiederkehrende Ausgabe automatisch pausiert: nicht buchbar';

  @override
  String get splitActRecurringResumed => 'Wiederkehrende Ausgabe fortgesetzt';

  @override
  String get splitActRecurringGenerated => 'Wiederkehrende Ausgabe erzeugt';

  @override
  String get splitActRecurringEdited => 'Wiederkehrende Ausgabe bearbeitet';

  @override
  String get splitActRecurringDeleted => 'Wiederkehrende Ausgabe gelöscht';

  @override
  String get splitActPaymentReversed => 'Zahlung storniert';

  @override
  String get splitActLedgerRestored => 'Buchung wiederhergestellt';

  @override
  String get splitActLedgerRemoved => 'Buchung entfernt';

  @override
  String get splitAddExpense => 'Ausgabe hinzufügen';

  @override
  String get splitEditExpense => 'Ausgabe bearbeiten';

  @override
  String get splitTitleLabel => 'Titel';

  @override
  String get splitPaidBy => 'Bezahlt von';

  @override
  String get splitAmount => 'Betrag';

  @override
  String get splitCurrency => 'Währung';

  @override
  String get splitHintEqual => 'Alle zahlen den gleichen Anteil.';

  @override
  String get splitHintPercentage =>
      'Gib für jedes ausgewählte Mitglied einen Prozentsatz ein. Die Summe muss 100 % sein.';

  @override
  String get splitHintExact =>
      'Gib für jedes ausgewählte Mitglied den exakten Betrag ein. Die Summe muss der Ausgabe entsprechen.';

  @override
  String get splitHintShares =>
      'Gib für jedes ausgewählte Mitglied einen ganzzahligen Anteil von 1 bis 1.000.000 ein.';

  @override
  String splitCurrentTotal(String total) {
    return 'Aktuelle Summe: $total';
  }

  @override
  String get splitParticipantsRequired => 'Wähle mindestens eine Person.';

  @override
  String get splitSettle => 'Ausgleichen';

  @override
  String get splitRegisterPayment => 'Zahlung eintragen';

  @override
  String get splitPayer => 'Zahler';

  @override
  String get splitPayee => 'Empfänger';

  @override
  String get splitSettlementSamePerson =>
      'Zahler und Empfänger müssen zwei verschiedene Personen sein.';

  @override
  String get splitReversePayment => 'Stornieren';

  @override
  String get splitReversePaymentConfirm => 'Diese Zahlung stornieren?';

  @override
  String splitReversePaymentConfirmDetail(
    String payer,
    String payee,
    String amount,
  ) {
    return '$payer an $payee, $amount. Eine Gegenbuchung hebt die Zahlung auf, die Salden stehen danach wie vorher. Die Zahlung bleibt als storniert im Verlauf.';
  }

  @override
  String splitDeletedNamed(String name) {
    return '„$name“ gelöscht.';
  }

  @override
  String splitFaultAmount(int digits) {
    String _temp0 = intl.Intl.pluralLogic(
      digits,
      locale: localeName,
      other:
          'Gib einen Betrag über 0 ein, mit höchstens $digits Stellen nach dem Komma.',
      one: 'Gib einen Betrag über 0 ein, mit höchstens einer Stelle nach dem Komma.',
      zero: 'Gib einen Betrag über 0 ohne Nachkommastellen ein.',
    );
    return '$_temp0';
  }

  @override
  String get splitExpenseSaved => 'Ausgabe gespeichert.';

  @override
  String splitExpenseDeleteTitle(String title) {
    return '„$title“ löschen?';
  }

  @override
  String get splitExpenseDeleteDetail =>
      'Die Ausgabe wird mit einer Gegenbuchung storniert und bleibt als gelöscht im Verlauf.';

  @override
  String get splitPaymentSaved => 'Zahlung eingetragen.';

  @override
  String get splitPaymentReversedDone => 'Zahlung storniert.';

  @override
  String get splitArchivedWrite =>
      'Die Gruppe ist archiviert. Ändern geht erst wieder, wenn sie wiederhergestellt ist.';

  @override
  String get splitNotOwner =>
      'Ändern kann das nur, wer es eingetragen hat oder die Gruppe verwaltet.';

  @override
  String get splitGone => 'Das gibt es in der Gruppe nicht mehr.';

  @override
  String get splitRecurringTitle => 'Wiederkehrend';

  @override
  String get splitRecurringEmpty => 'Keine wiederkehrenden Ausgaben.';

  @override
  String get splitRecurringAdd => 'Wiederkehrende Ausgabe hinzufügen';

  @override
  String get splitRecurringEdit => 'Wiederkehrende Ausgabe bearbeiten';

  @override
  String get splitRecurringNextDate => 'Nächster Termin';

  @override
  String get splitRecurringPaused => 'Pausiert';

  @override
  String get splitRecurringPause => 'Pausieren';

  @override
  String get splitRecurringResume => 'Fortsetzen';

  @override
  String get splitRecurringReasonSplitInvalid =>
      'Die Aufteilung lässt sich nicht buchen.';

  @override
  String get splitRecurringReasonNotAMember =>
      'Zahler oder Teilnehmende gehören nicht mehr zur Gruppe.';

  @override
  String get splitRecurringFailing =>
      'Buchung fehlgeschlagen - wird stündlich neu versucht';

  @override
  String get splitRecurringMissedQuestion =>
      'Während der Pause wurden Termine versäumt';

  @override
  String splitRecurringMissedSkip(String date) {
    return 'Ab $date fortsetzen';
  }

  @override
  String splitRecurringMissedBook(String date) {
    return 'Ab $date nachbuchen';
  }

  @override
  String splitRecurringMissedDetail(int count, String date) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Seit dem $date wurden $count Termine versäumt.',
      one: 'Seit dem $date wurde $count Termin versäumt.',
    );
    return '$_temp0';
  }

  @override
  String get splitRecurringPastQuestion =>
      'Das Datum liegt in der Vergangenheit';

  @override
  String splitRecurringPastSkip(String date) {
    return 'Ab $date beginnen';
  }

  @override
  String splitRecurringPastDetail(int count, String date) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Seit dem $date wären $count Termine fällig gewesen.',
      one: 'Seit dem $date wäre $count Termin fällig gewesen.',
    );
    return '$_temp0';
  }

  @override
  String get splitRecurringDeleteConfirm =>
      'Diese wiederkehrende Ausgabe löschen?';

  @override
  String get splitRecurringDeleteConfirmDetail =>
      'Es entstehen keine neuen Ausgaben mehr. Bereits gebuchte Ausgaben bleiben erhalten.';

  @override
  String get splitRecurringEditHint =>
      'Änderungen gelten ab dem nächsten Termin. Bereits gebuchte Ausgaben bleiben unverändert.';

  @override
  String splitRecurringDateBooked(String date) {
    return 'Bis $date ist bereits gebucht. Der nächste Termin muss danach liegen.';
  }

  @override
  String get splitInterval => 'Intervall';

  @override
  String get splitIntervalWeekly => 'Wöchentlich';

  @override
  String get splitIntervalMonthly => 'Monatlich';

  @override
  String get splitIntervalYearly => 'Jährlich';

  @override
  String get splitStatus => 'Status';

  @override
  String get splitFormerMember => 'Ehemalig';

  @override
  String get splitRecurringSaved => 'Wiederkehrende Ausgabe gespeichert.';

  @override
  String get splitAddGroup => 'Neue Gruppe';

  @override
  String get splitEditGroup => 'Gruppe bearbeiten';

  @override
  String get splitGroupName => 'Name';

  @override
  String get splitGroupDescription => 'Beschreibung';

  @override
  String get splitGroupType => 'Typ';

  @override
  String get splitDefaultSplit => 'Standard-Aufteilung';

  @override
  String get splitDefaultSplitHint =>
      'Neue Ausgaben in dieser Gruppe starten mit dieser Aufteilung und diesen Werten.';

  @override
  String get splitDefaultSplitInvalid =>
      'Prozentwerte müssen zusammen 100 ergeben.';

  @override
  String get splitArchiveGroup => 'Gruppe archivieren';

  @override
  String get splitArchiveGroupConfirm => 'Diese Gruppe archivieren?';

  @override
  String get splitDeleteGroup => 'Gruppe löschen';

  @override
  String get splitDeleteGroupConfirm =>
      'Diese leere Gruppe löschen? Gruppen mit Ausgaben müssen archiviert werden.';

  @override
  String get splitDeleteGroupConfirmDetail =>
      'Mitgliederliste, Standard-Aufteilung, Serienausgaben und das Aktivitätsprotokoll sind danach endgültig weg. Als leer gilt eine Gruppe schon ohne Ausgaben und Ausgleiche.';

  @override
  String get splitRestoreGroup => 'Wiederherstellen';

  @override
  String get splitGroupHasHistory =>
      'Die Gruppe hat Ausgaben oder Ausgleiche. Archiviere sie stattdessen.';

  @override
  String get splitFaultGroupName =>
      'Gib einen Namen mit höchstens 200 Zeichen ein.';

  @override
  String get splitReceipts => 'Belege';

  @override
  String get splitReceiptsHint => 'Kassenbon oder Rechnung zu dieser Ausgabe.';

  @override
  String splitReceiptDocumentName(String title, String group) {
    return 'Beleg: $title ($group)';
  }

  @override
  String get splitProof => 'Zahlungsnachweis';

  @override
  String get splitProofHint =>
      'Ein Nachweis, etwa der Screenshot der Überweisung.';

  @override
  String splitProofDocumentName(String group, String name) {
    return 'Zahlungsnachweis $group: $name';
  }

  @override
  String get splitReceiptFolder => 'Gemeinsame Ausgaben';

  @override
  String splitReceiptRemove(String name) {
    return '$name entfernen';
  }

  @override
  String get splitProofAdd => 'Nachweis hinzufügen';

  @override
  String get splitReceiptPending => 'Wird beim Speichern hochgeladen';

  @override
  String get splitProofPending => 'Wird beim Eintragen hochgeladen';

  @override
  String get splitAddMember => 'Mitglied hinzufügen';

  @override
  String get splitMember => 'Mitglied';

  @override
  String get splitRole => 'Rolle';

  @override
  String get splitCreateGuest => 'Gast erstellen';

  @override
  String get splitCreateAndAddGuest => 'Erstellen und hinzufügen';

  @override
  String get splitDisplayName => 'Anzeigename';

  @override
  String get splitUsernameOptional => 'Benutzername (optional)';

  @override
  String get splitTemporaryPassword => 'Temporäres Passwort';

  @override
  String get splitPhone => 'Telefon';

  @override
  String get splitEmail => 'E-Mail';

  @override
  String get splitBirthDate => 'Geburtsdatum';

  @override
  String get splitGuestSyncHint =>
      'Der Gast wird in Familienverwaltung, Kontakten und Geburtstagen ergänzt, wenn angegeben.';

  @override
  String get splitContactsSuffix => 'Kontakte';

  @override
  String get splitNoCandidates =>
      'Alle aus dem Haushalt sind schon in der Gruppe.';

  @override
  String get splitFaultGuestName =>
      'Gib einen Anzeigenamen mit höchstens 128 Zeichen ein.';

  @override
  String get splitEmailInUse =>
      'Diese E-Mail-Adresse gehört schon zu einem anderen Konto.';

  @override
  String splitMemberAdded(String name) {
    return '„$name“ hinzugefügt.';
  }

  @override
  String get eventAttachmentAdd => 'Anhang hinzufügen';

  @override
  String get eventAttachmentOther => 'Anderen Anhang wählen';

  @override
  String get eventAttachmentRemove => 'Anhang entfernen';

  @override
  String get eventAttachmentFormHint =>
      'Bild, PDF oder Dokument. Bilder erscheinen in den Termindetails.';

  @override
  String get eventAttachmentPending => 'Wird beim Speichern hochgeladen';

  @override
  String get eventAttachmentRemoved =>
      'Wird beim Speichern entfernt; das Dokument bleibt.';

  @override
  String eventAttachmentTooLarge(int size) {
    return 'Der Anhang darf höchstens $size MB groß sein.';
  }

  @override
  String get eventAttachmentWrongType =>
      'Diese Datei nimmt der Kalender nicht als Anhang.';

  @override
  String get eventAttachmentFolder => 'Kalendereinträge';

  @override
  String eventAttachmentDocumentName(String title, String name) {
    return '$title - $name';
  }

  @override
  String eventAttachmentDocumentDescription(String title) {
    return 'Anhang für Kalendereintrag \"$title\" hochgeladen.';
  }

  @override
  String get eventAttachmentOpen => 'Im Bereich Dokumente öffnen';

  @override
  String eventRepeatSummaryCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Termine',
      one: '$count Termin',
    );
    return '$_temp0';
  }

  @override
  String get eventRepeatEndAfter => 'Nach Anzahl';

  @override
  String get eventRepeatCount => 'Anzahl Termine';

  @override
  String get eventRepeatCountInvalid => '1 bis 9999';

  @override
  String get eventRepeatLastDayHint =>
      'Die Serie beginnt am ersten Monatsletzten ab dem Startdatum.';

  @override
  String get calendarSearchOpen => 'Termine suchen';

  @override
  String get calendarSearchHint =>
      'Finde einen Termin - auch wenn du das Datum nicht kennst.';

  @override
  String calendarSearchCount(int count) {
    return '$count Treffer';
  }

  @override
  String calendarSearchCountCapped(int shown, int total) {
    return '$shown von $total Treffern';
  }

  @override
  String calendarSearchEmpty(String query) {
    return 'Keine Termine für „$query“ gefunden.';
  }

  @override
  String get calendarSearchFailed =>
      'Suche fehlgeschlagen. Bitte erneut versuchen.';

  @override
  String get calendarSearchOffline =>
      'Die Suche braucht eine Verbindung zum Server.';

  @override
  String get calendarSearchClear => 'Suche leeren';

  @override
  String get ownCalendarsTitle => 'Kalender verwalten';

  @override
  String get ownCalendarNew => 'Neuer Kalender';

  @override
  String get ownCalendarEdit => 'Kalender bearbeiten';

  @override
  String get ownCalendarColor => 'Kalenderfarbe';

  @override
  String ownCalendarEventCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Termine',
      one: '$count Termin',
    );
    return '$_temp0';
  }

  @override
  String get ownCalendarDefault => 'Standardkalender';

  @override
  String ownCalendarDeleteTitle(String name) {
    return '\"$name\" löschen?';
  }

  @override
  String get ownCalendarDeleteDetail =>
      'Termine aus diesem Kalender werden in den Standardkalender verschoben, und sein Exportlink funktioniert danach nicht mehr.';

  @override
  String get ownCalendarFeedAdminOnly =>
      'Dieser Kalender wird exportiert. Nur ein Admin kann ihn löschen.';

  @override
  String ownCalendarNameInvalid(int limit) {
    return 'Gib dem Kalender einen Namen mit höchstens $limit Zeichen.';
  }

  @override
  String get ownCalendarGone => 'Diesen Kalender gibt es nicht mehr.';

  @override
  String get ownCalendarOrderChanged =>
      'Die Kalender wurden inzwischen geändert.';

  @override
  String get ownCalendarNotAllowed => 'Dafür fehlt dir das Recht am Kalender.';

  @override
  String get ownCalendarFailed =>
      'Das hat nicht geklappt. Bitte versuch es noch einmal.';

  @override
  String get ownCalendarsOffline =>
      'Kalender verwalten geht nur mit Verbindung zum Server.';

  @override
  String get ownCalendarsNotLoaded =>
      'Die Kalender konnten nicht geladen werden.';

  @override
  String get subscriptionsTitle => 'ICS-Abonnements';

  @override
  String get subscriptionsHint =>
      'Tipp: Das eignet sich auch für die Feiertage eines Landes, das die eingebaute Feiertags-Synchronisierung noch nicht abdeckt.';

  @override
  String get subscriptionsEmpty => 'Noch keine Abonnements.';

  @override
  String get subscriptionAdd => 'Abonnement hinzufügen';

  @override
  String get subscriptionEdit => 'Abonnement bearbeiten';

  @override
  String get subscriptionUrl => 'ICS-URL';

  @override
  String get subscriptionName => 'Name';

  @override
  String get subscriptionColor => 'Farbe';

  @override
  String get subscriptionSharedSwitch => 'Für alle sichtbar';

  @override
  String get subscriptionSubmit => 'Hinzufügen';

  @override
  String subscriptionSyncNamed(String name) {
    return '$name jetzt synchronisieren';
  }

  @override
  String get subscriptionLastSync => 'Zuletzt synchronisiert:';

  @override
  String get subscriptionNeverSynced => 'Noch nicht synchronisiert';

  @override
  String get subscriptionSyncError => 'Synchronisierungsfehler';

  @override
  String get subscriptionDeleteTitle =>
      'Möchtest du dieses Abonnement wirklich löschen? Alle zugehörigen Termine werden ebenfalls gelöscht.';

  @override
  String get subscriptionDeleteDetail =>
      'Betroffen sind nur die aus diesem Kalender importierten Termine, eigene Einträge bleiben. Die Quelle bleibt unberührt, ein erneutes Abonnieren holt die Termine zurück.';

  @override
  String get subscriptionPrivate => 'Privat';

  @override
  String get subscriptionShared => 'Geteilt';

  @override
  String get subscriptionAdded => 'Abonnement hinzugefügt.';

  @override
  String get subscriptionSynced => 'Abonnement synchronisiert.';

  @override
  String get subscriptionDeleted => 'Abonnement gelöscht.';

  @override
  String get subscriptionUpdated => 'Abonnement aktualisiert.';

  @override
  String get subscriptionGone => 'Dieses Abonnement gibt es nicht mehr.';

  @override
  String get subscriptionNameInvalid =>
      'Gib einen Namen mit höchstens 100 Zeichen ein.';

  @override
  String get subscriptionUrlInvalid =>
      'Gib die vollständige Adresse des Kalenders ein. Sie beginnt mit https://.';

  @override
  String get subscriptionUrlScheme => 'Die Adresse muss mit https:// beginnen.';

  @override
  String get subscriptionPrivateAddress =>
      'Diese Adresse liegt in einem privaten Netz und wird aus Sicherheitsgründen nicht abgerufen. Verwende eine öffentlich erreichbare Adresse.';

  @override
  String subscriptionHttpStatus(String status) {
    return 'Die Adresse hat keinen Kalender geliefert (Antwort $status). Prüfe die Adresse oder versuche es später noch einmal.';
  }

  @override
  String subscriptionTooLarge(String limit_mb) {
    return 'Der Kalender unter dieser Adresse ist größer als $limit_mb MB und kann nicht abgerufen werden.';
  }

  @override
  String get subscriptionNotOwner =>
      'Dieses Abonnement gehört einer anderen Person; ändern kann es nur sie.';

  @override
  String get subscriptionsOffline =>
      'Die Abonnements gehen nur mit Verbindung zum Server.';

  @override
  String get subscriptionsNotLoaded =>
      'Die Abonnements konnten nicht geladen werden.';

  @override
  String get importTitle => 'Kalender importieren';

  @override
  String get importDescription =>
      'Importiere Termine aus einer .ics-Datei oder einem geteilten Kalender einmalig als eigene, bearbeitbare Termine. Anders als ein Abonnement werden sie danach nicht mehr synchronisiert.';

  @override
  String get importFile => 'ICS-Datei';

  @override
  String get importPickFile => 'Tippen, um eine ICS-Datei auszuwählen';

  @override
  String get importRemoveFile => 'Datei entfernen';

  @override
  String get importUrl => 'Oder Feed-URL';

  @override
  String get importUrlHint =>
      'Adresse eines geteilten Kalenders (https:// oder webcal://).';

  @override
  String get importTarget => 'Zielkalender';

  @override
  String get importNewCalendar => 'Neuen Kalender erstellen';

  @override
  String get importNewCalendarName => 'Name des neuen Kalenders';

  @override
  String get importAssignees => 'Zuweisen an';

  @override
  String get importAssigneesHint =>
      'Neue Termine bekommen diese Personen. Ein schon importierter Termin mit derselben Kennung bekommt sie dazu - auch wenn seine Zuweisung von Hand entfernt wurde.';

  @override
  String get importSubmit => 'Importieren';

  @override
  String get importNoSource =>
      'Bitte eine Datei auswählen oder eine URL eingeben.';

  @override
  String get importNoCalendarName =>
      'Gib einen Namen für den neuen Kalender ein.';

  @override
  String importDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Termine importiert.',
      one: '$count Termin importiert.',
    );
    return '$_temp0';
  }

  @override
  String importDoneSkipped(int count, int skipped) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Termine importiert, $skipped bereits vorhanden.',
      one: '$count Termin importiert, $skipped bereits vorhanden.',
    );
    return '$_temp0';
  }

  @override
  String get importAllThere =>
      'Keine neuen Termine - alle waren bereits vorhanden.';

  @override
  String importDoneAssigned(int imported, int skipped, int assigned) {
    return 'Importiert: $imported, bereits vorhanden: $skipped, davon jetzt zugewiesen: $assigned.';
  }

  @override
  String get importCalendarGone => 'Den gewählten Kalender gibt es nicht mehr.';

  @override
  String get importFileUnreadable => 'Die Datei konnte nicht gelesen werden.';

  @override
  String get importOffline =>
      'Kalender importieren geht nur mit Verbindung zum Server.';

  @override
  String get eventResetAction => 'Auf Original zurücksetzen';

  @override
  String get eventResetDone => 'Änderungen zurückgesetzt.';

  @override
  String get eventResetPending =>
      'Zurückgesetzt. Der Originaltext kommt erst mit dem nächsten Abgleich zurück.';

  @override
  String get eventMoreActions => 'Weitere Aktionen';

  @override
  String get eventResetOffline =>
      'Keine Verbindung zum Server. Ohne Netz kann nicht zurückgesetzt werden.';

  @override
  String get birthdaysAdd => 'Geburtstag hinzufügen';

  @override
  String get birthdaysSearch => 'Geburtstage durchsuchen';

  @override
  String get birthdaysEmptyTitle => 'Noch keine Geburtstage';

  @override
  String get birthdaysEmptyDescription =>
      'Füge einen Geburtstag hinzu, damit er im Kalender und bei Erinnerungen erscheint.';

  @override
  String get birthdaysNoMatch => 'Kein Geburtstag passt zur Suche.';

  @override
  String get birthdayNewTitle => 'Neuer Geburtstag';

  @override
  String get birthdayEditTitle => 'Geburtstag bearbeiten';

  @override
  String get birthdayName => 'Name';

  @override
  String get birthdayDate => 'Geburtsdatum';

  @override
  String get birthdayDatePick => 'Datum wählen';

  @override
  String get birthdayYearUnknown => 'Jahr unbekannt';

  @override
  String get birthdayNameDay => 'Namenstag';

  @override
  String get birthdayNameDayMonth => 'Monat';

  @override
  String get birthdayNameDayDay => 'Tag';

  @override
  String get birthdayNameDayClear => 'Namenstag entfernen';

  @override
  String get birthdayNameDayHint =>
      'Verwendet dieselbe Erinnerung wie der Geburtstag.';

  @override
  String get birthdayNameDayIncomplete =>
      'Bitte Monat und Tag des Namenstags auswählen.';

  @override
  String get birthdayNotes => 'Notizen';

  @override
  String get birthdayNotesHint =>
      'Geschenkideen, Lieblingskuchen, Familiennotizen…';

  @override
  String get birthdayReminder => 'Erinnern';

  @override
  String get birthdayReminderNone => 'Keine';

  @override
  String get birthdayReminderOnDay => 'Am Tag selbst';

  @override
  String get birthdayReminder1Day => '1 Tag vorher';

  @override
  String get birthdayReminder2Days => '2 Tage vorher';

  @override
  String get birthdayReminder1Week => '1 Woche vorher';

  @override
  String get birthdayReminderCustom => 'Eigene Angabe';

  @override
  String get birthdayReminderAmount => 'Anzahl';

  @override
  String get birthdayReminderUnit => 'Einheit';

  @override
  String get birthdayReminderMinutes => 'Minuten';

  @override
  String get birthdayReminderHours => 'Stunden';

  @override
  String get birthdayReminderDays => 'Tage';

  @override
  String get birthdayReminderWeeks => 'Wochen';

  @override
  String birthdayReminderBefore(String duration) {
    return '$duration vorher';
  }

  @override
  String birthdayReminderAfterNoon(String duration) {
    return '$duration nach 12 Uhr';
  }

  @override
  String birthdayReminderAmountInvalid(int max) {
    return 'Für die eigene Erinnerung eine ganze Zahl von 1 bis $max eingeben.';
  }

  @override
  String get birthdayReminderTime =>
      'Erinnert wird um 12 Uhr, nur die Person, die den Geburtstag angelegt hat.';

  @override
  String birthdayTurnsAge(int age) {
    return 'wird $age';
  }

  @override
  String birthdayInDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'in $days Tagen',
      one: 'morgen',
    );
    return '$_temp0';
  }

  @override
  String birthdayNextOn(String date) {
    return 'Nächster Geburtstag am $date';
  }

  @override
  String birthdayNameDayOn(String date) {
    return 'Namenstag am $date';
  }

  @override
  String get birthdayMember =>
      'Mitglied des Haushalts. Das Datum steht auch im Profil.';

  @override
  String get birthdayDeleteTitle => 'Geburtstag löschen?';

  @override
  String get birthdayDeleteBody =>
      'Der Termin im Kalender und die Erinnerung werden mit gelöscht.';

  @override
  String birthdayDeleteMember(String name) {
    return 'Der Termin im Kalender und die Erinnerung werden mit gelöscht, und das Geburtsdatum verschwindet aus dem Profil von $name.';
  }

  @override
  String get birthdayGone => 'Diesen Geburtstag gibt es nicht mehr.';

  @override
  String get birthdayCreated => 'Geburtstag gespeichert.';

  @override
  String get birthdayUpdated => 'Geburtstag aktualisiert.';

  @override
  String get birthdayDeleted => 'Geburtstag gelöscht.';

  @override
  String get birthdayNameMissing => 'Name ist erforderlich';

  @override
  String get birthdayDateMissing => 'Bitte das Geburtsdatum wählen.';

  @override
  String get birthdayFailReadOnly => 'Du darfst Geburtstage nur lesen.';

  @override
  String get birthdayFailNoAccess =>
      'Du hast keinen Zugriff mehr auf Geburtstage.';

  @override
  String get birthdayOpen => 'Geburtstag öffnen';

  @override
  String birthdayDurationMinutes(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n Minuten',
      one: '1 Minute',
    );
    return '$_temp0';
  }

  @override
  String birthdayDurationHours(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n Stunden',
      one: '1 Stunde',
    );
    return '$_temp0';
  }

  @override
  String birthdayDurationDays(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n Tage',
      one: '1 Tag',
    );
    return '$_temp0';
  }

  @override
  String birthdayDurationWeeks(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n Wochen',
      one: '1 Woche',
    );
    return '$_temp0';
  }

  @override
  String get birthdaysImport => 'Aus Kontakten importieren';

  @override
  String get birthdaysImportTitle => 'Geburtstage aus Kontakten importieren';

  @override
  String get birthdaysImportIntro =>
      'Wähle Kontakte mit hinterlegtem Geburtstag aus, um sie zu übernehmen.';

  @override
  String get birthdaysImportAlreadyAdded => 'Bereits übernommen';

  @override
  String birthdaysImportLinkSuggest(String name) {
    return 'Mit $name verknüpfen?';
  }

  @override
  String get birthdaysImportNoBirthday => 'Kontakte ohne Geburtstag';

  @override
  String get birthdaysImportNoBirthdayHint =>
      'Für diese Kontakte ist kein Geburtstag hinterlegt - bitte manuell ergänzen.';

  @override
  String get birthdaysImportEmpty =>
      'Keine Kontakte mit Geburtstag gefunden. Trage Geburtstage direkt am Kontakt ein oder hole sie per vCard-Import bzw. Adressbuch-Sync.';

  @override
  String birthdaysImportSubmit(int count) {
    return '$count übernehmen';
  }

  @override
  String birthdaysImportSuccess(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Geburtstage übernommen.',
      one: '1 Geburtstag übernommen.',
    );
    return '$_temp0';
  }

  @override
  String get birthdaysImportNothingSelected =>
      'Bitte mindestens einen Kontakt auswählen.';

  @override
  String get birthdaysImportSelectAll => 'Alle auswählen';

  @override
  String get birthdaysImportDeselectAll => 'Alle abwählen';

  @override
  String get birthdaysImportOffline =>
      'Ohne Verbindung lassen sich keine Kontakte übernehmen.';

  @override
  String get birthdayContactLink => 'Mit Kontakt verknüpfen';

  @override
  String get birthdayContactNone => 'Keiner';

  @override
  String get birthdayContactHint =>
      'Beide Einträge führen dann zueinander. Das Datum bleibt getrennt.';

  @override
  String get birthdayContact => 'Kontakt';

  @override
  String get birthdayContactSuggest =>
      'Ein Kontakt heißt genauso, ist aber nicht verknüpft.';

  @override
  String get birthdayLink => 'Verknüpfen';

  @override
  String get birthdayLinked => 'Mit dem Kontakt verknüpft.';

  @override
  String get birthdayFailContactTaken =>
      'Dieser Kontakt ist schon mit einem anderen Geburtstag verknüpft.';

  @override
  String get birthdayFailContactsDenied =>
      'Dafür brauchst du Zugriff auf die Kontakte.';

  @override
  String get birthdayFailMemberNotLinkable =>
      'Der Geburtstag eines Mitglieds lässt sich nicht mit einem Kontakt verknüpfen.';

  @override
  String get birthdayFailContactMissing => 'Diesen Kontakt gibt es nicht mehr.';

  @override
  String get todayWeather => 'Wetter';

  @override
  String todayWeatherFeelsLike(
    int temp,
    int humidity,
    int wind,
    String windUnit,
  ) {
    return 'Gefühlt $temp° · $humidity% · Wind $wind $windUnit';
  }

  @override
  String todayWeatherHighLow(int max, int min) {
    return 'Höchstwert $max°, Tiefstwert $min°';
  }

  @override
  String todayWeatherAsOf(String time) {
    return 'Stand $time';
  }

  @override
  String get todayCountdowns => 'Stichtage';

  @override
  String todayCountdownDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Tage',
      one: '$count Tag',
    );
    return '$_temp0';
  }

  @override
  String todayCountdownWeeks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ca. $count Wochen',
      one: 'ca. $count Woche',
    );
    return '$_temp0';
  }

  @override
  String todayCountdownMonths(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ca. $count Monate',
      one: 'ca. $count Monat',
    );
    return '$_temp0';
  }

  @override
  String todayCountdownYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'ca. $count Jahre',
      one: 'ca. $count Jahr',
    );
    return '$_temp0';
  }

  @override
  String todayCountdownOverdue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'vor $count Tagen',
      one: 'vor $count Tag',
    );
    return '$_temp0';
  }

  @override
  String todayCountdownMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '+$count weitere',
      one: '+$count weiterer',
    );
    return '$_temp0';
  }

  @override
  String get ownWeatherTitle => 'Mein Standort';

  @override
  String get ownWeatherDescription =>
      'Das Wetter auf „Heute“ nutzt diesen Standort. Ist keiner gesetzt, gilt der Haushalts-Standardstandort.';

  @override
  String get ownWeatherUseHousehold => 'Haushalts-Standard verwenden';

  @override
  String get ownWeatherSourceUser => 'Eigener Standort aktiv';

  @override
  String get ownWeatherSourceHousehold => 'Haushalts-Standardstandort aktiv';

  @override
  String get ownWeatherSaved => 'Standort gespeichert';

  @override
  String get ownWeatherReset => 'Auf Haushalts-Standard zurückgesetzt';

  @override
  String get ownWeatherNone => 'Für den Haushalt ist kein Wetter eingerichtet.';

  @override
  String get weatherWmo0 => 'Klarer Himmel';

  @override
  String get weatherWmo1 => 'Überwiegend klar';

  @override
  String get weatherWmo2 => 'Teilweise bewölkt';

  @override
  String get weatherWmo3 => 'Bedeckt';

  @override
  String get weatherWmo45 => 'Nebel';

  @override
  String get weatherWmo48 => 'Eisnebel';

  @override
  String get weatherWmo51 => 'Leichter Nieselregen';

  @override
  String get weatherWmo53 => 'Nieselregen';

  @override
  String get weatherWmo55 => 'Starker Nieselregen';

  @override
  String get weatherWmo61 => 'Leichter Regen';

  @override
  String get weatherWmo63 => 'Regen';

  @override
  String get weatherWmo65 => 'Starker Regen';

  @override
  String get weatherWmo71 => 'Leichter Schneefall';

  @override
  String get weatherWmo73 => 'Schneefall';

  @override
  String get weatherWmo75 => 'Starker Schneefall';

  @override
  String get weatherWmo77 => 'Schneekörner';

  @override
  String get weatherWmo80 => 'Leichte Schauer';

  @override
  String get weatherWmo81 => 'Schauer';

  @override
  String get weatherWmo82 => 'Starke Schauer';

  @override
  String get weatherWmo85 => 'Leichte Schneeschauer';

  @override
  String get weatherWmo86 => 'Schneeschauer';

  @override
  String get weatherWmo95 => 'Gewitter';

  @override
  String get weatherWmo96 => 'Gewitter mit Hagel';

  @override
  String get weatherWmo99 => 'Schweres Gewitter';

  @override
  String get searchOpen => 'Suchen';

  @override
  String get searchHint =>
      'Ab 2 Zeichen findest du deine Einträge aus allen Bereichen, sogar über Wortteile.';

  @override
  String get searchNoResults => 'Keine Ergebnisse gefunden.';

  @override
  String get searchFailed => 'Suche gerade nicht verfügbar.';

  @override
  String searchCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Ergebnisse',
      one: '1 Ergebnis',
    );
    return '$_temp0';
  }

  @override
  String get searchActivity => 'Aktivität';

  @override
  String get searchArchived => 'Archiviert';

  @override
  String get searchActivityRunning => 'Laufen';

  @override
  String get searchActivityCycling => 'Radfahren';

  @override
  String get searchActivitySwimming => 'Schwimmen';

  @override
  String get searchActivityStrength => 'Kraft';

  @override
  String get searchActivityYoga => 'Yoga';

  @override
  String get searchActivityWalking => 'Gehen';

  @override
  String get searchActivityOther => 'Sonstiges';

  @override
  String get quickLinkAdd => 'Schnellzugriff hinzufügen';

  @override
  String get quickLinkAddTitle => 'Neuer Schnellzugriff';

  @override
  String get quickLinkAdded => 'Schnellzugriff angelegt';

  @override
  String get quickLinkColorLabel => 'Farbe';

  @override
  String quickLinkDeleteConfirm(String name) {
    return '„$name“ wirklich löschen?';
  }

  @override
  String get quickLinkDeleteError =>
      'Der Schnellzugriff konnte nicht gelöscht werden.';

  @override
  String get quickLinkDeleted => 'Schnellzugriff gelöscht';

  @override
  String get quickLinkEditTitle => 'Schnellzugriff bearbeiten';

  @override
  String get quickLinkEmptyManage =>
      'Hier landen die Links, die auf der Übersicht stehen sollen.';

  @override
  String quickLinkErrorLimitReached(int limit) {
    return 'Mehr als $limit Schnellzugriffe passen nicht auf die Übersicht.';
  }

  @override
  String get quickLinkErrorLinkGone =>
      'Diesen Schnellzugriff gibt es nicht mehr.';

  @override
  String get quickLinkIconClear => 'Bild entfernen';

  @override
  String get quickLinkIconHint =>
      'Wähle ein eingebautes Symbol oder ein eigenes Bild. Ohne beides steht der Anfangsbuchstabe auf der gewählten Farbe.';

  @override
  String get quickLinkIconPick => 'Bild wählen';

  @override
  String get quickLinkIconSymbol => 'Symbol wählen';

  @override
  String get quickLinkLoadError =>
      'Die Schnellzugriffe konnten nicht geladen werden.';

  @override
  String get quickLinkManage => 'Verwalten';

  @override
  String get quickLinkManageTitle => 'Schnellzugriffe';

  @override
  String get quickLinkNameLabel => 'Name';

  @override
  String get quickLinkNamePlaceholder => 'z. B. Jellyfin';

  @override
  String get quickLinkNameRequired => 'Bitte einen Namen eingeben.';

  @override
  String get quickLinkNotYours => 'Von jemand anderem';

  @override
  String get quickLinkOrderError =>
      'Die Reihenfolge konnte nicht gespeichert werden.';

  @override
  String get quickLinkPrivateBadge => 'Nur für mich sichtbar';

  @override
  String get quickLinkSaveError =>
      'Der Schnellzugriff konnte nicht gespeichert werden.';

  @override
  String get quickLinkSaved => 'Schnellzugriff gespeichert';

  @override
  String get quickLinkUrlHint =>
      'Ohne http:// oder https:// wird https:// ergänzt.';

  @override
  String get quickLinkUrlInvalid => 'Diese Adresse lässt sich nicht lesen.';

  @override
  String get quickLinkUrlLabel => 'Adresse';

  @override
  String get quickLinkUrlPlaceholder => 'z. B. 192.168.1.5:8096';

  @override
  String get quickLinkUrlProtocol =>
      'Die Adresse muss mit http:// oder https:// beginnen.';

  @override
  String get quickLinkUrlRequired => 'Bitte eine Adresse eingeben.';

  @override
  String get quickLinkUrlTooLong => 'Diese Adresse ist zu lang.';

  @override
  String get quickLinkVisibilityAll => 'Alle im Haushalt';

  @override
  String get quickLinkVisibilityHint =>
      'Ein privater Schnellzugriff erscheint nur auf deiner Übersicht.';

  @override
  String get quickLinkVisibilityLabel => 'Sichtbar für';

  @override
  String get quickLinkVisibilityPrivate => 'Nur für mich';

  @override
  String get quickLinksTitle => 'Schnellzugriffe';

  @override
  String get feedCalendarTitle => 'Kalender-Feed exportieren';

  @override
  String get feedCalendarDescription =>
      'Abonniere deinen Yuvomi-Kalender schreibgeschützt in Apple Kalender, Google Kalender oder Thunderbird.';

  @override
  String get feedCalendarHint =>
      'Wer diesen Link kennt, kann deine sichtbaren Termine lesen. Teile ihn nur mit deinen eigenen Geräten.';

  @override
  String get feedBirthdaysTitle => 'Geburtstagskalender exportieren';

  @override
  String get feedBirthdaysDescription =>
      'Alle gespeicherten Geburtstage und Namenstage als jährliche ganztägige Termine, auch ohne Erinnerung. In jeder Kalender-App mit ICS-Unterstützung abonnierbar.';

  @override
  String get feedBirthdaysHint =>
      'Wer diesen Link hat, kann alle im Haushalt gespeicherten Geburtstage und Namenstage sehen, auch ohne Erinnerung. Nur auf eigenen Geräten verwenden.';

  @override
  String get feedInventoryTitle => 'Fristen exportieren';

  @override
  String get feedInventoryDescription =>
      'Anstehende Garantie-Enddaten und selbst angelegte Fristen (TÜV, Service, ...) aus deinem Inventar schreibgeschützt in Apple Kalender, Google Kalender oder Thunderbird abonnieren.';

  @override
  String get feedInventoryHint =>
      'Wer diesen Link kennt, sieht, welche Fristen deiner Gegenstände bald anstehen. Nur mit eigenen Geräten teilen.';

  @override
  String get feedScheduleTitle => 'Schichtplan exportieren';

  @override
  String get feedScheduleDescription =>
      'Abonniere deine eigenen anstehenden Schichten schreibgeschützt in Apple Kalender, Google Kalender oder Thunderbird.';

  @override
  String get feedScheduleHint =>
      'Wer diesen Link kennt, kann deine eigenen anstehenden Schichten sehen. Nur mit eigenen Geräten teilen.';

  @override
  String get feedWasteTitle => 'Feed für Abholungen';

  @override
  String get feedWasteDescription =>
      'Abonniere anstehende Abholungen in deiner eigenen Kalender-App.';

  @override
  String get feedWasteHint =>
      'Wer diesen Link kennt, kann anstehende Abholungen sehen. Nur mit eigenen Geräten teilen.';

  @override
  String get feedCycleTitle => 'Zyklus exportieren';

  @override
  String get feedCycleDescription =>
      'Deine eingetragenen und vorhergesagten Perioden (samt Eisprung und fruchtbarem Fenster, falls verfolgt) schreibgeschützt in Apple Kalender, Google Kalender oder Thunderbird abonnieren.';

  @override
  String get feedCycleHint =>
      'Wer diesen Link kennt, sieht deine Zyklusdaten. Nur mit eigenen Geräten teilen.';

  @override
  String get feedActivate => 'Feed aktivieren';

  @override
  String get feedCopy => 'Adresse kopieren';

  @override
  String get feedCopied => 'Adresse kopiert';

  @override
  String get feedDisableConfirm =>
      'Feed deaktivieren? Bestehende Abos erhalten keine Updates mehr.';

  @override
  String get feedDisableConfirmDetail =>
      'Der Link liefert sofort nichts mehr. Späteres Einschalten erzeugt eine neue Adresse, die alle Abonnenten von Hand nachtragen müssen.';

  @override
  String get feedRegenerate => 'Neuen Link erzeugen';

  @override
  String get feedRegenerateConfirm =>
      'Neuen Link erzeugen? Der alte Link funktioniert danach nicht mehr.';

  @override
  String get feedRegenerateConfirmDetail =>
      'Geräte und Dienste mit dem alten Link erhalten keine Aktualisierungen mehr und zeigen je nach App weiter ihren letzten Stand oder gar nichts, bis dort die neue Adresse eingetragen ist.';

  @override
  String get feedSubscribe => 'In Kalender-App abonnieren';

  @override
  String get feedUrlLabel => 'Feed-Adresse';

  @override
  String get feedShowAssignees => 'Zugewiesene Personen im Titel anzeigen';

  @override
  String get feedShowAssigneesHint =>
      'Ergänzt die zugewiesenen Familienmitglieder im Titel jedes Termins, den dieser Feed exportiert - z. B. „Poolparty (Mama, Papa)\". Wirkt sofort auf bestehende Abos.';

  @override
  String get feedIncludeBirthdays => 'Geburtstage einschließen';

  @override
  String get feedIncludeBirthdaysHint =>
      'Bei einem separaten Geburtstagsabo ausschalten, damit Geburtstage und Namenstage nicht doppelt erscheinen.';

  @override
  String get feedSaved => 'Gespeichert';

  @override
  String get feedWasteTypesLabel => 'Enthaltene Arten';

  @override
  String get feedWasteTypesHint =>
      'Deaktiviere eine Art, um sie aus dem Feed auszuschließen. Sind alle (oder keine) aktiviert, sind alle Arten enthalten.';

  @override
  String get feedPageTitle => 'Feed-Abos';

  @override
  String get feedPageDescription =>
      'Termine, Geburtstage, Mahlzeiten, Fristen, Schichten, Abholungen und Zyklus schreibgeschützt in der eigenen Kalender-App abonnieren.';

  @override
  String get feedSubscribeNone =>
      'Keine App auf diesem Gerät nimmt Kalender-Abos an. Kopiere die Adresse und trage sie in deiner Kalender-App ein.';

  @override
  String get feedRegenerateDone => 'Neuer Link erzeugt';

  @override
  String get feedDisable => 'Feed deaktivieren';

  @override
  String get healthTabPrevention => 'Vorsorge';

  @override
  String get preventionRecFailTypeGone =>
      'Die gewählte Art gibt es nicht mehr.';

  @override
  String get preventionRecEmptyTitle => 'Noch keine Vorsorge-Einträge';

  @override
  String get preventionRecEmptyBody =>
      'Impfungen und Vorsorgeuntersuchungen erscheinen hier, sobald sie protokolliert sind.';

  @override
  String get preventionRecAdd => 'Vorsorge hinzufügen';

  @override
  String get preventionRecEdit => 'Vorsorge bearbeiten';

  @override
  String get preventionRecSaved => 'Eintrag gespeichert.';

  @override
  String get preventionRecDeleted => 'Eintrag gelöscht.';

  @override
  String get preventionRecDueTitle => 'Fällig / überfällig';

  @override
  String preventionRecOverdueDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Seit $count Tagen überfällig',
      one: 'Seit $count Tag überfällig',
    );
    return '$_temp0';
  }

  @override
  String get preventionRecDueToday => 'Heute fällig';

  @override
  String preventionRecDueInDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Fällig in $count Tagen',
      one: 'Fällig in $count Tag',
    );
    return '$_temp0';
  }

  @override
  String get preventionRecPerson => 'Person';

  @override
  String get preventionRecLoadError =>
      'Vorsorge-Daten konnten nicht geladen werden.';

  @override
  String preventionRecCareBanner(String name) {
    return 'Du trägst für $name ein.';
  }

  @override
  String get preventionRecFieldType => 'Art';

  @override
  String get preventionRecNoType => 'Keine Art (freier Name)';

  @override
  String get preventionRecFieldName => 'Name';

  @override
  String get preventionRecFieldGivenOn => 'Datum';

  @override
  String get preventionRecFieldDose => 'Dosis-Nr.';

  @override
  String preventionRecDoseShort(int value) {
    return 'Dosis $value';
  }

  @override
  String get preventionRecFieldProvider => 'Behandelnde Person / Praxis';

  @override
  String get preventionRecFieldBatch => 'Charge';

  @override
  String get preventionRecFieldNote => 'Notiz';

  @override
  String get preventionRecFieldInterval => 'Intervall';

  @override
  String get preventionRecFieldNextDue => 'Nächste Fälligkeit (überschreiben)';

  @override
  String get preventionRecFieldOffset => 'Erinnerungs-Vorlauf (Tage)';

  @override
  String get preventionRecMoreDetails => 'Weitere Angaben';

  @override
  String get preventionRecRequired => 'Dieses Feld ist erforderlich.';

  @override
  String preventionRecPersonMe(String name) {
    return '$name · Ich';
  }

  @override
  String preventionRecReadOnlyBanner(String name) {
    return 'Du siehst die Daten von $name und darfst sie nur lesen.';
  }

  @override
  String get preventionRecIntervalHint =>
      'Leer lassen für das Intervall der Art.';

  @override
  String get preventionRecOffsetHint => 'Leer lassen für 30 Tage vorher.';

  @override
  String get preventionRecDoseInvalid => 'Bitte eine ganze Zahl ab 1 eingeben.';

  @override
  String get preventionRecOffsetInvalid =>
      'Bitte eine ganze Zahl von 0 bis 365 eingeben.';

  @override
  String get preventionRecDeleteTitle => 'Eintrag löschen?';

  @override
  String get preventionRecClearNextDue => 'Fälligkeit entfernen';

  @override
  String get healthTabActivity => 'Aktivität';

  @override
  String get healthActPrevWeek => 'Vorherige Woche';

  @override
  String get healthActNextWeek => 'Nächste Woche';

  @override
  String get healthActAdd => 'Training erfassen';

  @override
  String get healthActEdit => 'Bearbeiten';

  @override
  String get healthActNoData => 'Keine Einheiten in dieser Woche.';

  @override
  String get healthActLogTitle => 'Trainings-Log';

  @override
  String get healthActLoadError => 'Aktivitäten konnten nicht geladen werden.';

  @override
  String get healthActSaved => 'Einheit gespeichert.';

  @override
  String get healthActDeleted => 'Einheit gelöscht.';

  @override
  String get healthActChartTitle => 'Dauer je Wochentag';

  @override
  String get healthActTotalCount => 'Einheiten';

  @override
  String get healthActTotalDuration => 'Gesamt-Dauer';

  @override
  String get healthActTotalDistance => 'Gesamt-Distanz';

  @override
  String get healthActTotalCalories => 'Kalorien';

  @override
  String get healthActTypeRunning => 'Laufen';

  @override
  String get healthActTypeCycling => 'Radfahren';

  @override
  String get healthActTypeSwimming => 'Schwimmen';

  @override
  String get healthActTypeStrength => 'Kraft';

  @override
  String get healthActTypeYoga => 'Yoga';

  @override
  String get healthActTypeWalking => 'Gehen';

  @override
  String get healthActTypeOther => 'Sonstiges';

  @override
  String get healthActTypeCustom => 'Eigene…';

  @override
  String get healthActFieldType => 'Art';

  @override
  String get healthActTypePlaceholder => 'Art wählen';

  @override
  String get healthActFieldCustomType => 'Eigene Art';

  @override
  String get healthActFieldPerformedAt => 'Durchgeführt am';

  @override
  String get healthActFieldDuration => 'Dauer (Min)';

  @override
  String get healthActFieldDistance => 'Distanz (km)';

  @override
  String get healthActFieldCalories => 'Kalorien (kcal)';

  @override
  String get healthActFieldIntensity => 'Intensität';

  @override
  String get healthActFieldNote => 'Notiz';

  @override
  String get healthActIntensityNone => 'Keine Angabe';

  @override
  String get healthActIntensityLow => 'Leicht';

  @override
  String get healthActIntensityModerate => 'Mittel';

  @override
  String get healthActIntensityHigh => 'Hoch';

  @override
  String get healthActMon => 'Mo';

  @override
  String get healthActTue => 'Di';

  @override
  String get healthActWed => 'Mi';

  @override
  String get healthActThu => 'Do';

  @override
  String get healthActFri => 'Fr';

  @override
  String get healthActSat => 'Sa';

  @override
  String get healthActSun => 'So';

  @override
  String healthActMin(String value) {
    return '$value Min';
  }

  @override
  String healthActKm(String value) {
    return '$value km';
  }

  @override
  String healthActKcal(String value) {
    return '$value kcal';
  }

  @override
  String get healthActDeleteTitle => 'Einheit löschen?';

  @override
  String get healthActNumberInvalid => 'Bitte eine Zahl ab 0 eingeben.';

  @override
  String get healthActWholeInvalid => 'Bitte eine ganze Zahl ab 0 eingeben.';

  @override
  String healthActWeekRange(String from, String to) {
    return '$from – $to';
  }

  @override
  String healthActDayMinutes(String day, String minutes) {
    return '$day: $minutes';
  }

  @override
  String get healthTabLabs => 'Laborwerte';

  @override
  String get healthDisclaimer =>
      'Nur zur persönlichen Dokumentation. Kein Ersatz für ärztliche Beratung, Diagnose oder Behandlung.';

  @override
  String get healthLabAdd => 'Befund hinzufügen';

  @override
  String get healthLabEdit => 'Bearbeiten';

  @override
  String get healthLabEmptyTitle => 'Noch keine Laborwerte';

  @override
  String get healthLabEmptyBody =>
      'Laborbefunde mit Referenzbereichen erscheinen hier.';

  @override
  String get healthLabLoadError => 'Laborwerte konnten nicht geladen werden.';

  @override
  String get healthLabReportsTitle => 'Befunde';

  @override
  String get healthLabNoAnalytes =>
      'Für diesen Befund sind noch keine Analyten erfasst.';

  @override
  String get healthLabColAnalyte => 'Analyt';

  @override
  String get healthLabColValue => 'Wert';

  @override
  String get healthLabColReference => 'Referenz';

  @override
  String get healthLabColFlag => 'Bewertung';

  @override
  String get healthLabFlagLow => 'Niedrig';

  @override
  String get healthLabFlagNormal => 'Normal';

  @override
  String get healthLabFlagHigh => 'Hoch';

  @override
  String get healthLabTrendTitle => 'Verlauf';

  @override
  String get healthLabTrendTooFew =>
      'Mindestens zwei Befunde nötig, um einen Verlauf zu zeigen.';

  @override
  String get healthLabFieldReportDate => 'Befunddatum';

  @override
  String get healthLabFieldLabName => 'Labor';

  @override
  String get healthLabFieldNote => 'Notiz';

  @override
  String get healthLabDateRequired => 'Befunddatum ist erforderlich.';

  @override
  String get healthLabResultsTitle => 'Analyten';

  @override
  String get healthLabResultsNone => 'Noch keine Analyten.';

  @override
  String get healthLabResultAnalyte => 'Analyt';

  @override
  String get healthLabResultValue => 'Wert';

  @override
  String get healthLabResultUnit => 'Einheit';

  @override
  String get healthLabResultRefLow => 'Referenz min.';

  @override
  String get healthLabResultRefHigh => 'Referenz max.';

  @override
  String get healthLabResultFlagPreview => 'Bewertung:';

  @override
  String get healthLabResultAdd => 'Analyt hinzufügen';

  @override
  String get healthLabResultUpdate => 'Analyt speichern';

  @override
  String get healthLabResultAnalyteRequired => 'Analyt-Name ist erforderlich.';

  @override
  String get healthLabResultValueRequired =>
      'Bitte einen gültigen Wert eingeben.';

  @override
  String get healthLabDeleteConfirm =>
      'Diesen Befund wirklich löschen? Alle Analyten werden mitgelöscht.';

  @override
  String get healthLabDeleteConfirmDetail =>
      'Die Verlaufskurven dieser Werte verlieren ihre Messpunkte, auch dort, wo dieser Befund der einzige war. Rückgängig machen lässt sich das nicht.';

  @override
  String get healthLabDeleted => 'Befund gelöscht.';

  @override
  String get healthLabSaved => 'Befund gespeichert.';

  @override
  String healthLabAbnormal(int count) {
    return '$count auffällig';
  }

  @override
  String healthLabAnalyteCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Analyten',
      one: '1 Analyt',
    );
    return '$_temp0';
  }

  @override
  String healthLabTrendShowFor(String name) {
    return 'Verlauf von $name zeigen';
  }

  @override
  String healthLabTrendUnit(String unit) {
    return 'Einheit: $unit';
  }

  @override
  String healthLabReference(String range) {
    return 'Referenz $range';
  }

  @override
  String get healthLabNumberInvalid => 'Bitte eine Zahl eingeben.';

  @override
  String healthLabResultRemove(String name) {
    return '$name entfernen';
  }

  @override
  String healthLabTrendHeading(String name) {
    return 'Verlauf · $name';
  }

  @override
  String get healthTabFasting => 'Fasten';

  @override
  String get fastingStart => 'Fasten starten';

  @override
  String get fastingFinish => 'Fasten beenden';

  @override
  String get fastingHistory => 'Historie';

  @override
  String get fastingNoHistory => 'Noch keine abgeschlossenen Fasten';

  @override
  String get fastingEmptyBody =>
      'Starte einen persönlichen Fasten-Timer und behalte deine Historie im Blick.';

  @override
  String get fastingReady => 'Bereit für deinen nächsten Fastenstart';

  @override
  String fastingStartedAt(String date) {
    return 'Gestartet am $date';
  }

  @override
  String fastingElapsedDays(int days) {
    return 'Tag $days';
  }

  @override
  String get fastingGoalTitle => 'Dein Ziel';

  @override
  String get fastingGoalHours => 'Ziel in Stunden';

  @override
  String get fastingGoalHint => 'Ganze Stunden, höchstens 336 (14 Tage).';

  @override
  String get fastingUndoEnd => 'Beenden rückgängig';

  @override
  String get fastingReadOnly => 'Fastentagebuch nur zum Lesen';

  @override
  String fastingTargetAt(String date) {
    return 'Zielzeit: $date';
  }

  @override
  String get fastingSafetyDialog =>
      'Yuvomi dient der Aufzeichnung und ist weder ein Medizinprodukt noch medizinischer Rat. Fasten ist nicht für alle geeignet. Hol dir fachlichen Rat, besonders bei Schwangerschaft oder Stillzeit, für Kinder und Jugendliche, bei früheren Essstörungen, Diabetes, relevanten Medikamenten oder chronischen Erkrankungen. Du kannst das Fasten jederzeit beenden.';

  @override
  String get fastingSafetyTitle => 'Bevor du beginnst';

  @override
  String get fastingSaveError => 'Fasten konnte nicht gespeichert werden.';

  @override
  String get fastingLoadError => 'Fasten konnte nicht geladen werden.';

  @override
  String get fastingCustom => 'Benutzerdefiniert';

  @override
  String get fastingNoGoal => 'Ohne Ziel';

  @override
  String get fastingClockElapsed => 'Verstrichen';

  @override
  String get fastingClockRemaining => 'Verbleibend';

  @override
  String get fastingLoadMore => '10 weitere laden';

  @override
  String get fastingFinishedTitle => 'Fasten beendet';

  @override
  String fastingRatingValue(String value) {
    return '$value von 5 Sternen';
  }

  @override
  String get fastingElapsed => 'Fastenzeit';

  @override
  String get fastingRemaining => 'Verbleibend';

  @override
  String get fastingSinceLast => 'Seit dem letzten Fasten';

  @override
  String get fastingNoRecord => 'Kein Eintrag';

  @override
  String get fastingStatsTitle => 'Statistik';

  @override
  String get fastingStatsCount => 'Fasten insgesamt';

  @override
  String get fastingStatsTotal => 'Gesamtdauer';

  @override
  String get fastingStatsAverage => 'Durchschnitt';

  @override
  String get fastingStatsCurrentStreak => 'Aktuelle Serie';

  @override
  String get fastingStatsLongestStreak => 'Längste Serie';

  @override
  String get fastingStatsWeekly => 'Fasten der letzten sieben Tage';

  @override
  String get fastingAllTime => 'Gesamter Zeitraum';

  @override
  String get fastingThisYear => 'Dieses Jahr';

  @override
  String get fastingLast30Days => 'Letzte 30 Tage';

  @override
  String get fastingChartLegend =>
      'Tatsächliche Dauer (links) und erfasstes Ziel (rechts); die Werte sind Summen je Abschlusstag.';

  @override
  String get fastingConflict =>
      'Der Eintrag wurde inzwischen geändert. Der Stand ist neu geladen.';

  @override
  String fastingGoalReachedOver(String time) {
    return 'Ziel erreicht · +$time';
  }

  @override
  String fastingLineElapsed(String time) {
    return 'Fastenzeit: $time';
  }

  @override
  String fastingLineRemaining(String time) {
    return 'Verbleibend: $time';
  }

  @override
  String fastingDays(int count) {
    return '$count Tg.';
  }

  @override
  String fastingHours(int count) {
    return '$count Std.';
  }

  @override
  String fastingMinutes(int count) {
    return '$count Min.';
  }

  @override
  String get fastingConfirm => 'Bestätigen';

  @override
  String get fastingGoalSaved => 'Ziel gespeichert.';

  @override
  String get fastingExport => 'CSV exportieren';

  @override
  String get fastingEarlier => 'Ich habe früher begonnen';

  @override
  String get fastingBackfill => 'Abgeschlossenes Fasten eintragen';

  @override
  String get fastingEditStart => 'Beginn bearbeiten';

  @override
  String get fastingDeleted => 'Fasten gelöscht';

  @override
  String get fastingCompletedFrom => 'Abgeschlossen ab';

  @override
  String get fastingCompletedTo => 'Abgeschlossen bis';

  @override
  String get fastingWallTimeError =>
      'Diese Ortszeit existiert in der erfassten Zeitzone nicht. Bitte eine andere Zeit wählen.';

  @override
  String get fastingZoneMode => 'Informationen am Zifferblatt';

  @override
  String get fastingZoneTimer => 'Nur Zeitmesser';

  @override
  String get fastingZoneEducational => 'Allgemeine Phasen';

  @override
  String get fastingZoneDetails => 'Über diese Phasen';

  @override
  String get fastingZoneMeal => 'Verarbeitung der letzten Mahlzeit';

  @override
  String get fastingZoneStored => 'Nutzung gespeicherter Energie';

  @override
  String get fastingZoneKetones => 'Zunehmende Nutzung von Fett und Ketonen';

  @override
  String get fastingZoneLater =>
      'Ab 24 Stunden: individuelle Reaktionen unterscheiden sich';

  @override
  String get fastingZoneVariability =>
      'Diese allgemeinen Phasen überlappen. Der Übergang zur stärkeren Nutzung von Fett und Ketonen ist unterschiedlich, häufig über 12-36 Stunden. Dieser Zeitmesser misst keinen Stoffwechselzustand; längeres Fasten ist nicht unbedingt besser.';

  @override
  String get fastingNotifications => 'Benachrichtigungen';

  @override
  String get fastingStartDate => 'Startdatum';

  @override
  String get fastingEndDate => 'Enddatum';

  @override
  String get fastingNote => 'Notiz';

  @override
  String get fastingClockDefault => 'Standardanzeige des Timers';

  @override
  String get fastingClockAuto => 'Automatisch (nach Ziel)';

  @override
  String get fastingGoalNextHint =>
      'Eine Zieländerung aktualisiert das aktuelle Fasten und das Standardziel für künftige Fastenzeiten.';

  @override
  String get fastingRemindGoalToggle =>
      'Benachrichtige mich, wenn ich mein Ziel erreiche';

  @override
  String get fastingRemindNextToggle =>
      'Erinnere mich, wenn es Zeit für das nächste Fasten ist';

  @override
  String get fastingReminderHint =>
      'Nach dem Ende folgt die Erinnerung nach dem Rest des 24-Stunden-Zyklus. Keine Erinnerung ohne Ziel oder bei Zielen ab 24 Stunden.';

  @override
  String get fastingEditTitle => 'Fasten bearbeiten';

  @override
  String get fastingRating => 'Wie fühlst du dich?';

  @override
  String get fastingClearRating => 'Bewertung entfernen';

  @override
  String get fastingFinishedHint =>
      'Das Ende ist gespeichert. Du kannst Zeiten anpassen und eine Bewertung oder Notiz ergänzen.';

  @override
  String get fastingRangeError =>
      'Das Ende muss nach dem Beginn liegen und darf nicht in der Zukunft liegen.';

  @override
  String get fastingSettingsTitle => 'Fasten - Einstellungen';

  @override
  String get fastingSettingsMenu => 'Einstellungen';

  @override
  String get fastingMore => 'Weitere Aktionen';

  @override
  String get fastingSettingsSaved => 'Gespeichert';

  @override
  String get fastingOverlap =>
      'Dieses Fasten überschneidet sich mit einem anderen.';

  @override
  String fastingZoneLine(String zone) {
    return 'Zeitzone: $zone';
  }

  @override
  String get fastingGoalInvalid => 'Ganze Stunden von 1 bis 336.';

  @override
  String fastingStar(int value) {
    return '$value von 5 Sternen wählen';
  }

  @override
  String get fastingExportNoApp =>
      'Auf diesem Gerät nimmt keine App die Datei an.';

  @override
  String get fastingExportFailed => 'Die Fasten ließen sich nicht weitergeben.';

  @override
  String get fastingFilterRange =>
      '„Abgeschlossen ab“ muss vor „Abgeschlossen bis“ liegen.';

  @override
  String get fastingFilterClear => 'Filter entfernen';

  @override
  String get fastingNoneInRange =>
      'Keine abgeschlossenen Fasten in diesem Zeitraum.';

  @override
  String get cycleTitle => 'Zyklus';

  @override
  String get cycleEmptyTitle => 'Noch keine Zyklusdaten';

  @override
  String get cycleEmptyDesc =>
      'Erfasse deine erste Periode, um Vorhersagen, Kalender und Statistik zu sehen.';

  @override
  String get cycleAdd => 'Periode nachtragen';

  @override
  String get cycleLoadError => 'Zyklusdaten konnten nicht geladen werden.';

  @override
  String get cycleSaved => 'Gespeichert.';

  @override
  String get cycleTodayTitle => 'Heute';

  @override
  String get cycleTodayStartPeriod => 'Periode gestartet';

  @override
  String get cycleTodayEndPeriod => 'Periode beendet';

  @override
  String get cycleTodayLogDay => 'Tag protokollieren';

  @override
  String get cycleTodayStartedToast => 'Periode für heute erfasst.';

  @override
  String get cycleTodayEndedToast => 'Periode beendet.';

  @override
  String get cycleCalendarTitle => 'Kalender';

  @override
  String get cycleCalendarPrevMonth => 'Vorheriger Monat';

  @override
  String get cycleCalendarNextMonth => 'Nächster Monat';

  @override
  String get cycleWeekdayMon => 'Mo';

  @override
  String get cycleWeekdayTue => 'Di';

  @override
  String get cycleWeekdayWed => 'Mi';

  @override
  String get cycleWeekdayThu => 'Do';

  @override
  String get cycleWeekdayFri => 'Fr';

  @override
  String get cycleWeekdaySat => 'Sa';

  @override
  String get cycleWeekdaySun => 'So';

  @override
  String get cycleLegendPeriod => 'Periode';

  @override
  String get cycleLegendToday => 'Heute';

  @override
  String get cycleLegendLogged => 'Eintrag';

  @override
  String get cycleHistoryTitle => 'Verlauf';

  @override
  String get cycleHistoryOngoing => 'laufend';

  @override
  String cycleHistoryFlowHeaviest(String value) {
    return 'Max. $value';
  }

  @override
  String get cycleFlowLabel => 'Blutungsstärke';

  @override
  String get cycleFlowNone => 'Keine';

  @override
  String get cycleFlowSpotting => 'Schmierblutung';

  @override
  String get cycleFlowLight => 'Leicht';

  @override
  String get cycleFlowMedium => 'Mittel';

  @override
  String get cycleFlowHeavy => 'Stark';

  @override
  String get cycleSymptomLabel => 'Symptome';

  @override
  String get cycleSymptomCramps => 'Krämpfe';

  @override
  String get cycleSymptomHeadache => 'Kopfschmerz';

  @override
  String get cycleSymptomBackache => 'Rückenschmerz';

  @override
  String get cycleSymptomBloating => 'Blähbauch';

  @override
  String get cycleSymptomTenderBreasts => 'Spannen der Brust';

  @override
  String get cycleSymptomAcne => 'Unreine Haut';

  @override
  String get cycleSymptomFatigue => 'Müdigkeit';

  @override
  String get cycleSymptomNausea => 'Übelkeit';

  @override
  String get cycleSymptomCravings => 'Heißhunger';

  @override
  String get cycleSymptomInsomnia => 'Schlaflosigkeit';

  @override
  String get cycleSymptomConstipation => 'Verstopfung';

  @override
  String get cycleSymptomDiarrhea => 'Durchfall';

  @override
  String get cycleSymptomJointPain => 'Gelenkschmerzen';

  @override
  String get cycleSymptomDizziness => 'Schwindel';

  @override
  String get cycleSymptomHotFlashes => 'Hitzewallungen';

  @override
  String get cycleSymptomSwelling => 'Wassereinlagerungen';

  @override
  String get cycleSymptomLibidoChange => 'Veränderte Libido';

  @override
  String get cycleSymptomDischargeChange => 'Veränderter Ausfluss';

  @override
  String get cycleSymptomAppetiteChange => 'Veränderter Appetit';

  @override
  String get cycleSymptomConcentrationDifficulty =>
      'Konzentrationsschwierigkeiten';

  @override
  String get cycleIntensityMild => 'Leicht';

  @override
  String get cycleIntensityModerate => 'Mäßig';

  @override
  String get cycleIntensitySevere => 'Stark';

  @override
  String get cycleBbtLabel => 'Basaltemperatur';

  @override
  String get cycleBbtPlaceholder => 'z. B. 36,50';

  @override
  String get cycleBbtUnitLabel => 'Einheit';

  @override
  String get cycleBbtCelsius => '°C';

  @override
  String get cycleBbtFahrenheit => '°F';

  @override
  String get cycleBbtHint =>
      'Optional. Bei regelmäßiger Messung kann ein Temperaturanstieg den Eisprung im aktuellen Zyklus bestätigen.';

  @override
  String get cycleMoodGreat => 'Sehr gut';

  @override
  String get cycleMoodGood => 'Gut';

  @override
  String get cycleMoodNeutral => 'Neutral';

  @override
  String get cycleMoodSensitive => 'Empfindlich';

  @override
  String get cycleMoodSad => 'Traurig';

  @override
  String get cycleMoodIrritable => 'Gereizt';

  @override
  String get cycleMoodAnxious => 'Ängstlich';

  @override
  String get cycleFieldStartDate => 'Beginn';

  @override
  String get cycleFieldEndDate => 'Ende (optional)';

  @override
  String get cycleFieldNote => 'Notiz';

  @override
  String get cyclePeriodAdd => 'Periode nachtragen';

  @override
  String get cyclePeriodEdit => 'Periode bearbeiten';

  @override
  String get cyclePeriodWarningFuture =>
      'Startdatum liegt in der Zukunft - Vorhersagen basieren nur auf vergangenen Perioden.';

  @override
  String get cyclePeriodWarningOverlap =>
      'Überschneidet sich mit einer bereits erfassten Periode.';

  @override
  String get cycleDayLogTitle => 'Tag protokollieren';

  @override
  String get cycleMucusLabel => 'Zervixschleim';

  @override
  String get cycleMucusHint =>
      'Optional. Veränderungen der Konsistenz können helfen, das fruchtbare Fenster einzugrenzen.';

  @override
  String get cycleMucusNone => 'Keine';

  @override
  String get cycleMucusDry => 'Trocken';

  @override
  String get cycleMucusSticky => 'Zäh';

  @override
  String get cycleMucusCreamy => 'Cremig';

  @override
  String get cycleMucusWatery => 'Wässrig';

  @override
  String get cycleMucusEggwhite => 'Eiklar';

  @override
  String get cycleTestLabel => 'Tests';

  @override
  String get cycleTestLhLabel => 'LH-Test';

  @override
  String get cycleTestPregnancyLabel => 'Schwangerschaftstest';

  @override
  String get cycleTestUnset => 'Nicht getestet';

  @override
  String get cycleTestNegative => 'Negativ';

  @override
  String get cycleTestPositive => 'Positiv';

  @override
  String get cycleFeelingsLabel => 'Gefühle';

  @override
  String get cycleIntimacyLabel => 'Intimität';

  @override
  String get cycleIntimacyHint =>
      'Bleibt privat, auch wenn dieser Tag mit der Familie geteilt wird.';

  @override
  String get cycleIntimacyNone => 'Keine Angabe';

  @override
  String get cycleIntimacyProtected => 'Geschützt';

  @override
  String get cycleIntimacyUnprotected => 'Ungeschützt';

  @override
  String get cycleIntimacySolo => 'Solo';

  @override
  String get cycleEndBeforeStart =>
      'Das Ende darf nicht vor dem Beginn liegen.';

  @override
  String get cyclePeriodDeleted => 'Periode gelöscht.';

  @override
  String get cycleLogDeleted => 'Tageseintrag gelöscht.';

  @override
  String get healthTabCycle => 'Zyklus';

  @override
  String cycleDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Tage',
      one: '$count Tag',
    );
    return '$_temp0';
  }

  @override
  String cycleLengthDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Zyklus $count Tage',
      one: 'Zyklus $count Tag',
    );
    return '$_temp0';
  }

  @override
  String cycleDayFormTitle(String date) {
    return 'Tag protokollieren · $date';
  }

  @override
  String get cycleMoreDetails => 'Weitere Angaben';

  @override
  String get cycleMoreDetailsHint =>
      'Basaltemperatur, Zervixschleim, Tests, Intimität';

  @override
  String cycleTempRange(String low, String high, String unit) {
    return 'Die Basaltemperatur liegt zwischen $low und $high $unit.';
  }

  @override
  String cycleSymptomWith(String symptom, String strength) {
    return '$symptom · $strength';
  }

  @override
  String get cycleLegendIntimacy => 'Intimität';

  @override
  String get cycleNoPeriodsYet => 'Noch keine Perioden erfasst.';

  @override
  String get cyclePhaseMenstruation => 'Menstruation';

  @override
  String get cyclePhaseFollicular => 'Follikelphase';

  @override
  String get cyclePhaseFertile => 'Fruchtbares Fenster';

  @override
  String get cyclePhaseOvulation => 'Eisprung';

  @override
  String get cyclePhaseLuteal => 'Lutealphase';

  @override
  String get cycleStatusNextPeriod => 'Nächste Periode';

  @override
  String get cycleStatusToday => 'heute erwartet';

  @override
  String get cycleStatusFertileWindow => 'Fruchtbares Fenster';

  @override
  String get cycleStatusOvulation => 'Eisprung';

  @override
  String get cycleStatusOvulationConfirmed => 'Eisprung bestätigt';

  @override
  String get cycleStatusAvgCycle => 'Ø Zykluslänge';

  @override
  String get cycleStatusAvgPeriod => 'Ø Periodenlänge';

  @override
  String get cycleStatusCycleVariation => 'Zyklusschwankung';

  @override
  String get cycleStatusRegular => 'Regelmäßig';

  @override
  String get cycleStatusIrregular => 'Unregelmäßig';

  @override
  String get cycleStatusNotEnoughData => 'Zu wenig Daten';

  @override
  String get cycleStatusFertilitySuppressedNote =>
      'Fruchtbares Fenster pausiert: hormonelle Verhütung.';

  @override
  String cycleStatusNextPeriodRangeSub(String date) {
    return 'Mittel: $date';
  }

  @override
  String get cycleStatsSourceDefault =>
      'Standardannahme (noch keine Historie erfasst)';

  @override
  String get cycleTrendsTypical => 'Typisch';

  @override
  String get cycleTrendsAtypical => 'Untypisch';

  @override
  String get cycleLegendPredicted => 'Vorhergesagt';

  @override
  String get cycleLegendFertile => 'Fruchtbar';

  @override
  String get cycleLegendOvulation => 'Eisprung';

  @override
  String get cycleFertilityDisclaimer =>
      'Die Angaben zu fruchtbarem Fenster und Eisprung beruhen auf der Kalendermethode. Sie ersetzen keine Verhütung und keine ärztliche Beratung.';

  @override
  String get cycleFertilityDisclaimerConfirmed =>
      'Der Eisprung dieses Zyklus wurde durch einen Temperaturanstieg bestätigt. Künftige Zyklen beruhen weiterhin auf der Kalendermethode; das ersetzt keine Verhütung und keine ärztliche Beratung.';

  @override
  String get cycleBubblePeriodToday =>
      'Periode heute erwartet - jetzt starten?';

  @override
  String get cycleBubblePeriodStillOpen =>
      'Deine Periode läuft laut Eintrag noch - jetzt beenden?';

  @override
  String get cyclePregnancyTitle => 'Schwangerschaft';

  @override
  String cyclePregnancyWeek(String weeks, int days) {
    return 'SSW $weeks + $days';
  }

  @override
  String cyclePregnancyTrimester(int n) {
    return '$n. Trimester';
  }

  @override
  String cyclePregnancyDueDate(String date) {
    return 'Entbindungstermin: $date';
  }

  @override
  String get cyclePregnancyProgressLabel => 'Schwangerschaftsfortschritt';

  @override
  String get cyclePregnancyNoDate =>
      'Schwangerschaft aktiv. Lege einen Entbindungstermin fest, um SSW und Countdown zu sehen.';

  @override
  String get cyclePregnancyPaused => 'Zyklusvorhersagen sind pausiert.';

  @override
  String cycleRingDayBadge(String day) {
    return 'Tag $day';
  }

  @override
  String get cycleSettingsOpen => 'Einstellungen';

  @override
  String get cycleSettingsTitle => 'Zyklus-Einstellungen';

  @override
  String get cycleSettingsCycleLength => 'Durchschnittliche Zykluslänge';

  @override
  String get cycleSettingsPeriodLength => 'Durchschnittliche Periodenlänge';

  @override
  String get cycleSettingsLutealLength => 'Länge der Lutealphase';

  @override
  String get cycleSettingsDaysUnit => 'Tage';

  @override
  String get cycleSettingsTrackFertility => 'Fruchtbares Fenster anzeigen';

  @override
  String get cycleSettingsAutoHint =>
      'Bleibt eines der beiden Felder leer, rechnet Yuvomi den Wert aus deinen eingetragenen Perioden aus.';

  @override
  String get cycleSettingsRemindPeriodDaysBefore => 'Periode-Erinnerung';

  @override
  String get cycleSettingsRemindOff => 'Aus';

  @override
  String get cycleSettingsRemindSameDay => 'Am Tag selbst';

  @override
  String get cycleSettingsRemindPeriodDaysBeforeHint =>
      'Benachrichtigt dich vor dem vorhergesagten Beginn deiner nächsten Periode.';

  @override
  String get cycleSettingsRemindLogDaily => 'Täglich an das Eintragen erinnern';

  @override
  String get cycleSettingsDefaultVisibility =>
      'Standard-Sichtbarkeit neuer Einträge';

  @override
  String get cycleSettingsDefaultVisibilityHint =>
      'Gilt für neu geloggte Perioden und Tages-Einträge. Pro Eintrag jederzeit änderbar.';

  @override
  String get cycleSettingsPregnancyMode => 'Schwangerschafts-Modus';

  @override
  String get cycleSettingsDueDate => 'Errechneter Entbindungstermin';

  @override
  String get cycleSettingsPregnancyHint =>
      'Im Schwangerschafts-Modus werden Perioden- und Eisprung-Vorhersagen angehalten. Tages-Logging bleibt möglich.';

  @override
  String get cycleSettingsSaved => 'Einstellungen gespeichert.';

  @override
  String get cycleSettingsContraception => 'Verhütungsmethode';

  @override
  String get cycleSettingsContraceptionHint =>
      'Hormonelle Methoden pausieren automatisch die Vorhersage des fruchtbaren Fensters.';

  @override
  String get cycleSettingsContraceptionUnset => 'Nicht angegeben';

  @override
  String get cycleSettingsPerimenopauseMode => 'Perimenopause-Modus';

  @override
  String get cycleSettingsPerimenopauseModeHint =>
      'Vorhersagen erscheinen als Spanne statt als einzelnes Datum; die Regelmäßigkeits-Einschätzung entfällt.';

  @override
  String get cycleSettingsShowPms => 'PMS-Fenster anzeigen';

  @override
  String get cycleSettingsNotifyPartner => 'Partner/-in benachrichtigen';

  @override
  String get cycleSettingsNotifyPartnerHint =>
      'Die gewählte Person erhält nur das vorhergesagte Datum, nie Symptome, Notizen oder andere Einträge.';

  @override
  String get cycleSettingsNotifyPartnerNoEligible =>
      'Kein geeignetes Haushaltsmitglied verfügbar - benachrichtigt werden können nur Mitglieder mit Zugriff auf das Health-Modul.';

  @override
  String get cycleSettingsNotifyPartnerDaysBefore =>
      'Erinnerung an Partner/-in';

  @override
  String get cycleSaveError => 'Konnte nicht gespeichert werden.';

  @override
  String get cycleContraceptionNone => 'Keine';

  @override
  String get cycleContraceptionPill => 'Pille';

  @override
  String get cycleContraceptionHormonalIud => 'Hormonspirale';

  @override
  String get cycleContraceptionCopperIud => 'Kupferspirale';

  @override
  String get cycleContraceptionImplant => 'Hormonimplantat';

  @override
  String get cycleContraceptionInjection => 'Hormonspritze';

  @override
  String get cycleContraceptionPatch => 'Verhütungspflaster';

  @override
  String get cycleContraceptionRing => 'Vaginalring';

  @override
  String get cycleContraceptionCondom => 'Kondom';

  @override
  String get cycleContraceptionOther => 'Andere';

  @override
  String cycleInDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'in $count Tagen',
      one: 'in $count Tag',
    );
    return '$_temp0';
  }

  @override
  String cycleOverdueDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Tage überfällig',
      one: '$count Tag überfällig',
    );
    return '$_temp0';
  }

  @override
  String cycleSourceHistory(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Basierend auf deinen letzten $count Perioden',
      one: 'Basierend auf deiner letzten Periode',
    );
    return '$_temp0';
  }

  @override
  String cycleSourceHistoryOther(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Basierend auf den letzten $count Perioden',
      one: 'Basierend auf der letzten Periode',
    );
    return '$_temp0';
  }

  @override
  String cycleSourceInsufficient(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Vorerst ein Standardwert - noch $count weitere Perioden für eine persönliche Vorhersage',
      one:
          'Vorerst ein Standardwert - noch $count weitere Periode für eine persönliche Vorhersage',
    );
    return '$_temp0';
  }

  @override
  String cyclePeriodOverdueHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Periode ist seit $count Tagen überfällig - jetzt starten?',
      one: 'Periode ist seit $count Tag überfällig - jetzt starten?',
    );
    return '$_temp0';
  }

  @override
  String cyclePregnancyCountdown(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'noch $count Tage',
      one: 'noch $count Tag',
    );
    return '$_temp0';
  }

  @override
  String cyclePregnancyOverdue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Tage über Termin',
      one: '$count Tag über Termin',
    );
    return '$_temp0';
  }

  @override
  String cycleRingLabel(String phase, int day, int total) {
    return '$phase · Zyklustag $day von $total';
  }

  @override
  String cycleWholeDays(int first, int last) {
    return 'Ganze Tage von $first bis $last.';
  }

  @override
  String get cycleSettingsApplyToAllHint =>
      'Setzt alle bereits geloggten Perioden und Tages-Einträge auf die oben gewählte Sichtbarkeit.';

  @override
  String cycleSettingsApplyToAllValue(String visibility) {
    return 'Alle Einträge auf $visibility setzen';
  }

  @override
  String cycleSettingsApplyToAllConfirm(String visibility) {
    return 'Alle bestehenden Zyklus-Einträge auf $visibility setzen?';
  }

  @override
  String get cycleImportButton => 'Importieren';

  @override
  String get cycleImportTitle => 'Perioden-Historie importieren';

  @override
  String get cycleImportExplainer =>
      'CSV-Datei oder eingefügter Text: eine Zeile je Periode als „start_date,end_date“ (Enddatum optional), Datum im Format JJJJ-MM-TT oder TT.MM.JJJJ, getrennt durch Komma oder Semikolon.';

  @override
  String get cycleImportFileLabel => 'CSV-Datei auswählen';

  @override
  String get cycleImportPasteLabel => 'Oder CSV-Text einfügen';

  @override
  String cycleImportResultToast(String imported, String skipped) {
    return '$imported importiert, $skipped übersprungen.';
  }

  @override
  String get cycleImportErrorsTitle =>
      'Diese Zeilen konnten nicht importiert werden:';

  @override
  String get cycleImportEmptyError =>
      'Bitte eine CSV-Datei auswählen oder Text einfügen.';

  @override
  String get cycleImportError => 'Import fehlgeschlagen.';

  @override
  String get cycleFeedLink => 'Vorhergesagten Zyklus im Kalender abonnieren';

  @override
  String cycleImportTooLarge(String limitKb) {
    return 'Der Text ist größer als $limitKb KB. Importiere die Perioden in kleineren Teilen.';
  }

  @override
  String get cycleImportNoRows =>
      'Die Datei enthält nur eine Kopfzeile und keine Perioden.';

  @override
  String cycleImportTooManyRows(String limit) {
    return 'Ein Import darf höchstens $limit Perioden enthalten. Teile die Datei auf.';
  }

  @override
  String cycleSettingsApplyToAllDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Sichtbarkeit aktualisiert ($count Einträge).',
      one: 'Sichtbarkeit aktualisiert ($count Eintrag).',
    );
    return '$_temp0';
  }

  @override
  String get cycleTrendsTitle => 'Trends';

  @override
  String get cycleTrendsCycleLength => 'Zykluslänge';

  @override
  String get cycleTrendsSymptomFrequency => 'Symptom-Häufigkeit';

  @override
  String get cycleTrendsSeverityTrend => 'Schweregrad-Verlauf';

  @override
  String cycleTrendsCyclePatternSentence(
    String symptom,
    int occurred,
    int total,
    String phase,
  ) {
    return 'Du hast $symptom in $occurred von $total letzten Zyklen während $phase eingetragen.';
  }

  @override
  String cycleTrendsCyclePatternDaysBefore(String symptom, int days) {
    return '$symptom tritt häufig $days Tage vor deiner Periode auf.';
  }

  @override
  String cycleTrendsCyclePatternNone(String symptom, int total) {
    return '$symptom kam in deinen letzten $total Zyklen nicht wieder vor.';
  }

  @override
  String cycleTrendsTypicalRangeLabel(int min, int max) {
    return 'Allgemein üblicher Bereich: $min-$max Tage';
  }

  @override
  String get cycleTrendsSymptomTracked => 'Eingetragen';

  @override
  String get cycleTrendsSymptomPredicted => 'Tritt hier häufig auf';

  @override
  String get cycleTrendsPhaseOther => 'Sonstige';

  @override
  String get cycleTrendsDetails => 'Details';

  @override
  String get cycleTrendsFeelingFrequency => 'Gefühls-Häufigkeit';

  @override
  String get cycleTrendsFlowLoad => 'Blutungsintensität je Zyklus';

  @override
  String get cycleTrendsFlowLoadCaption =>
      'Beruht auf deinen Blutungs-Einträgen - je vollständiger du protokollierst, desto aussagekräftiger.';

  @override
  String cycleTrendsFlowLoadValue(int load, String days) {
    return '$load ($days protokolliert)';
  }

  @override
  String get cycleTrendsHeavyBleedingHintHeavy =>
      'Deine letzten Perioden wurden mehrfach als „stark“ eingetragen - ärztliche Beratung dazu kann sinnvoll sein.';

  @override
  String get cycleTrendsHeavyBleedingHintLong =>
      'Mindestens eine deiner letzten Perioden dauerte länger als eine Woche - ärztliche Beratung dazu kann sinnvoll sein.';

  @override
  String get cycleTrendsPainTitle => 'Schmerzen';

  @override
  String get cycleTrendsPainCurrentCycleLabel => 'Schmerztage in diesem Zyklus';

  @override
  String get cycleTrendsPainAvgPerCycleLabel => 'Ø Schmerztage je Zyklus';

  @override
  String get cycleTrendsPainAvgIntensityLabel => 'Ø Stärke';

  @override
  String cycleBubblePeakPainDay(String symptom) {
    return 'Heute ist laut deinem Muster oft der stärkste Schmerztag ($symptom).';
  }

  @override
  String cycleBubbleLikelySymptomsToday(String symptoms) {
    return 'Heute wahrscheinlich: $symptoms';
  }

  @override
  String cycleBubblePmsWindow(String weekday) {
    return 'PMS-Fenster wahrscheinlich ab $weekday';
  }

  @override
  String cycleBubbleUpcomingSymptom(String weekday, String symptom) {
    return 'Ab $weekday wahrscheinlich: $symptom';
  }

  @override
  String get cycleCalendarLikelihoodTitle => 'Symptom-Muster';

  @override
  String get cycleCalendarLikelihoodCaption =>
      'Wähle ein Symptom, um zu sehen, an welchen Tagen es laut deiner Historie häufig auftritt.';

  @override
  String get cycleLegendPms => 'PMS-Fenster (Muster)';

  @override
  String cycleTrendsChartLabel(String title, String values) {
    return '$title: $values';
  }

  @override
  String get healthTabNutrition => 'Nährwerte';

  @override
  String get nutritionEmptyTitle => 'Noch keine Nährwerte erfasst';

  @override
  String get nutritionEmptyDesc =>
      'Trage ein, was du gegessen hast - die Zahlen stehen auf der Packung.';

  @override
  String get nutritionAdd => 'Nährwerte erfassen';

  @override
  String get nutritionEdit => 'Eintrag bearbeiten';

  @override
  String get nutritionSaved => 'Eintrag gespeichert.';

  @override
  String get nutritionDeleted => 'Eintrag gelöscht.';

  @override
  String get nutritionEntriesTitle => 'Einträge';

  @override
  String get nutritionTodayTitle => 'Heute';

  @override
  String get nutritionTargetTitle => 'Tagesziel';

  @override
  String get nutritionTargetSet => 'Ziel setzen';

  @override
  String get nutritionTargetEdit => 'Ziel bearbeiten';

  @override
  String get nutritionTargetHint =>
      'Leer lassen, was du nicht verfolgen willst. Eine 0 ist ein Ziel, ein leeres Feld ist keines.';

  @override
  String get nutritionTargetNone => 'Noch kein Tagesziel gesetzt.';

  @override
  String get nutritionTargetNoneHint =>
      'Ohne Ziel zeigt diese Seite nur, was zusammengekommen ist.';

  @override
  String get nutritionTargetSaved => 'Tagesziel gespeichert.';

  @override
  String nutritionOfTarget(String value, String target, String unit) {
    return '$value von $target $unit';
  }

  @override
  String nutritionNoTargetValue(String value, String unit) {
    return '$value $unit';
  }

  @override
  String get nutritionLoadError => 'Nährwerte konnten nicht geladen werden.';

  @override
  String get nutritionFieldTitle => 'Bezeichnung';

  @override
  String get nutritionFieldConsumedAt => 'Zeitpunkt';

  @override
  String get nutritionFieldMealType => 'Mahlzeit';

  @override
  String get nutritionFieldNoMealType => 'Keine Mahlzeit';

  @override
  String get nutritionFieldNote => 'Notiz';

  @override
  String get nutritionMealBreakfast => 'Frühstück';

  @override
  String get nutritionMealLunch => 'Mittagessen';

  @override
  String get nutritionMealDinner => 'Abendessen';

  @override
  String get nutritionMealSnack => 'Snack';

  @override
  String get nutritionEnergyKcal => 'Energie';

  @override
  String get nutritionFat => 'Fett';

  @override
  String get nutritionSaturatedFat => 'davon gesättigte Fettsäuren';

  @override
  String get nutritionCarbs => 'Kohlenhydrate';

  @override
  String get nutritionSugar => 'davon Zucker';

  @override
  String get nutritionProtein => 'Eiweiß';

  @override
  String get nutritionSalt => 'Salz';

  @override
  String get nutritionFiber => 'Ballaststoffe';

  @override
  String get nutritionUnitKcal => 'kcal';

  @override
  String get nutritionUnitG => 'g';

  @override
  String get nutritionMoreDetails => 'Weitere Angaben';

  @override
  String get nutritionEntryGone => 'Diesen Eintrag gibt es nicht mehr.';

  @override
  String get nutritionVisibilityPrivate => 'Nur ich';

  @override
  String get nutritionVisibilityAll => 'Alle Familienmitglieder';

  @override
  String nutritionFieldStep(String step) {
    return 'Bitte in Schritten von $step eingeben.';
  }

  @override
  String nutritionFieldMax(String max) {
    return 'Höchstens $max.';
  }

  @override
  String get nutritionDeleteTitle => 'Eintrag löschen?';

  @override
  String get nutritionMoreDetailsHint => 'Fett, Kohlenhydrate, Eiweiß, Notiz';

  @override
  String get ownHealthTitle => 'Gesundheit';

  @override
  String get ownHealthDescription =>
      'Festlegen, welche Gesundheits-Ansichten bei dir erscheinen.';

  @override
  String get ownHealthCycleLabel => 'Zyklus anzeigen';

  @override
  String get ownHealthCycleHint =>
      'Gilt nur für deine eigene Ansicht. Schaltest du den Zyklus ab, bleibt er für die anderen im Haushalt sichtbar.';

  @override
  String get ownHealthCycleHouseholdOff =>
      'Der Zyklus ist zurzeit für den ganzen Haushalt abgeschaltet, deshalb erscheint er bei niemandem.';

  @override
  String get ownHealthCycleSaved => 'Zyklus-Ansicht gespeichert.';

  @override
  String get ownHealthCycleSettingsHint =>
      'Zykluslänge, Verhütung, Erinnerungen und Schwangerschafts-Modus stellst du auf der Zyklusseite ein.';

  @override
  String get ownHealthNotifyLabel => 'Betreuende Personen benachrichtigen';

  @override
  String get ownHealthNotifyHint =>
      'Eine betreuende Person sieht bereits beim Öffnen der App, was fällig ist. Diese Einstellung schickt ihr zusätzlich eine Push-Benachrichtigung mit deinem Namen - standardmäßig aus, denn die Betreuungs-Zusage allein bedeutet noch keine Benachrichtigung.';

  @override
  String get ownHealthNotifySaved =>
      'Benachrichtigungs-Einstellung gespeichert.';

  @override
  String get ownHealthVisibilityTitle => 'Standard-Sichtbarkeit';

  @override
  String get ownHealthVisibilityHint =>
      'Womit neue Einträge vorbelegt werden. Beim Eintragen lässt sich das jedes Mal ändern.';

  @override
  String get ownHealthVisibilityOther => 'Weitere Bereiche';

  @override
  String get ownHealthVisibilityApply => 'Bestehende Einträge mitziehen';

  @override
  String ownHealthVisibilityApplyHint(String area) {
    return 'Gespeichert. Sollen die vorhandenen Einträge unter $area auch umgestellt werden?';
  }

  @override
  String ownHealthVisibilityApplied(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Einträge umgestellt.',
      one: 'Ein Eintrag umgestellt.',
    );
    return '$_temp0';
  }

  @override
  String get ownHealthVisibilityCaregivers =>
      'Wer für dich eintragen darf, sieht dabei auch deine privaten Einträge, nur das Zyklus-Tagebuch nicht. Das legt ein Admin bei den Mitgliedern fest.';

  @override
  String get healthExportTitle => 'Export (CSV)';

  @override
  String get healthExportFrom => 'Von';

  @override
  String get healthExportTo => 'Bis';

  @override
  String get healthExportVitals => 'Vitalwerte';

  @override
  String get healthExportActivities => 'Aktivitäten';

  @override
  String get healthExportLabs => 'Laborwerte';

  @override
  String get healthExportMedsLogs => 'Einnahmeprotokoll';

  @override
  String get cycleExportCsv => 'Als CSV exportieren';

  @override
  String get healthExportHint =>
      'Teilt die Daten des gewählten Zeitraums als CSV-Datei. Ohne Datum gilt alles.';

  @override
  String get healthExportFailed => 'Der Export ließ sich nicht weitergeben.';

  @override
  String get healthExportClear => 'Datum leeren';

  @override
  String get healthExportNoDate => 'Kein Datum';

  @override
  String get vitalTrendTitle => 'Verlauf';

  @override
  String get vitalTrendWeek => 'Woche';

  @override
  String get vitalTrendMonth => 'Monat';

  @override
  String get vitalTrendYear => 'Jahr';

  @override
  String get vitalTrendPrevious => 'Vorheriger Zeitraum';

  @override
  String get vitalTrendNext => 'Nächster Zeitraum';

  @override
  String get vitalTrendBars => 'Balken: oben systolisch, unten diastolisch';

  @override
  String get vitalTrendNoData => 'Keine Messwerte im gewählten Zeitraum.';

  @override
  String get vitalTrendSparse => 'Zu wenige Messwerte für einen Trend.';

  @override
  String get adherenceTitle => 'Einnahmetreue';

  @override
  String adherencePeriod(int days) {
    return 'Letzte $days Tage';
  }

  @override
  String adherenceSummary(int taken, int planned) {
    return '$taken von $planned genommen';
  }

  @override
  String get adherenceNoData => 'Noch keine geplanten Dosen im Zeitraum.';

  @override
  String get adherenceNotStarted => 'Noch keine Einnahme protokolliert';

  @override
  String adherenceOf(String name) {
    return 'Einnahmetreue · $name';
  }

  @override
  String vitalTrendHeading(String kind) {
    return '$kind: Verlauf';
  }

  @override
  String get vitalTrendOffline =>
      'Ohne Verbindung: nur die Werte der letzten 90 Tage.';

  @override
  String get vitalTrendFailed => 'Verlauf nicht geladen.';

  @override
  String vitalTrendSpread(int count, String low, String high) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Messungen',
      one: 'Eine Messung',
    );
    return '$_temp0, von $low bis $high';
  }

  @override
  String vitalTrendCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Messungen',
      one: 'Eine Messung',
    );
    return '$_temp0';
  }

  @override
  String get inventoryOdometerChartTitle => 'Kilometerstand über die Zeit';

  @override
  String get housekeepingCheckIn => 'Einchecken';

  @override
  String get housekeepingCheckOut => 'Auschecken';

  @override
  String get housekeepingCheckInAgain => 'Erneut einchecken';

  @override
  String housekeepingCheckedInAt(String time) {
    return 'Eingecheckt um $time';
  }

  @override
  String housekeepingVisitToday(String from, String to) {
    return 'Heute da: $from – $to';
  }

  @override
  String housekeepingVisitRecordedAt(String time) {
    return 'Besuch erfasst um $time';
  }

  @override
  String get housekeepingNotHereToday => 'Heute noch nicht da';

  @override
  String housekeepingHourly(String amount) {
    return '$amount pro Stunde';
  }

  @override
  String get housekeepingScheduleDaily => 'Pro Besuch';

  @override
  String get housekeepingScheduleTwiceMonthly => 'Zweimal monatlich';

  @override
  String get housekeepingScheduleMonthly => 'Monatlich';

  @override
  String get housekeepingPresent => 'Gerade im Haus';

  @override
  String housekeepingPresentSince(String time) {
    return 'Im Haus seit $time';
  }

  @override
  String housekeepingPresentNames(String names) {
    return 'Gerade im Haus: $names';
  }

  @override
  String housekeepingVisitsIn(String month) {
    return 'Besuche im $month';
  }

  @override
  String get housekeepingNoVisits => 'Noch keine Besuche';

  @override
  String housekeepingSince(String time) {
    return 'seit $time';
  }

  @override
  String get housekeepingPending => 'Ausstehend';

  @override
  String get housekeepingPaid => 'Bezahlt';

  @override
  String get housekeepingNoWorkerTitle => 'Noch keine Haushaltshilfe';

  @override
  String get housekeepingNoWorkerHint =>
      'Ein Admin legt das Profil an, mit Kontakten, Tagessatz und Zahlungsrhythmus.';

  @override
  String housekeepingCheckedInNamed(String name) {
    return '$name eingecheckt.';
  }

  @override
  String housekeepingCheckedOutNamed(String name) {
    return '$name ausgecheckt.';
  }

  @override
  String housekeepingCalendarTitle(String name) {
    return 'Haushaltshilfe: $name';
  }

  @override
  String housekeepingPaymentTitle(String name) {
    return '$name für Haushaltshilfe bezahlen';
  }

  @override
  String housekeepingPaymentDescription(String date, String amount) {
    return 'Besuch am $date. Offener Betrag: $amount.';
  }

  @override
  String get housekeepingUnnamed => 'Haushaltshilfe';

  @override
  String get housekeepingFailAlreadyIn =>
      'Diese Haushaltshilfe ist schon eingecheckt.';

  @override
  String get housekeepingFailNotIn =>
      'Diese Haushaltshilfe ist schon ausgecheckt.';

  @override
  String get housekeepingFailTooLate =>
      'Das Auschecken lässt sich nicht mehr zurücknehmen.';

  @override
  String get housekeepingFailReadOnly =>
      'Du darfst die Haushaltshilfe nur ansehen.';

  @override
  String get housekeepingFailNoAccess =>
      'Du hast keinen Zugriff mehr auf die Haushaltshilfe.';

  @override
  String get housekeepingFailGone =>
      'Diese Haushaltshilfe gibt es nicht mehr. Die Seite wird neu geladen.';

  @override
  String get housekeepingProfileTitle => 'Profil der Haushaltshilfe';

  @override
  String get housekeepingPhone => 'Telefon';

  @override
  String get housekeepingEmail => 'E-Mail';

  @override
  String get housekeepingNotes => 'Notizen';

  @override
  String get housekeepingBilling => 'Abrechnungsart';

  @override
  String get housekeepingDailyRate => 'Tagessatz';

  @override
  String get housekeepingHourlyRate => 'Stundensatz';

  @override
  String get housekeepingSchedule => 'Zahlungsrhythmus';

  @override
  String get housekeepingFailAdminOnly =>
      'Das darf nur ein Admin mit angemeldeter Verwaltung (Mehr → Verwaltung).';

  @override
  String get housekeepingFailAmountsHidden =>
      'Bezahlen kann nur, wer die Beträge der Haushaltshilfe sehen darf.';

  @override
  String get housekeepingFailInvalid =>
      'Der Server nimmt diese Angaben nicht an.';

  @override
  String get housekeepingPrevMonth => 'Vorheriger Monat';

  @override
  String get housekeepingNextMonth => 'Nächster Monat';

  @override
  String get housekeepingCurrentMonth => 'Aktuell';

  @override
  String housekeepingMonthLine(int count, String pending, String paid) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Besuche',
      one: '1 Besuch',
    );
    return '$_temp0 · offen $pending · bezahlt $paid';
  }

  @override
  String housekeepingMonthCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Besuche',
      one: '1 Besuch',
    );
    return '$_temp0';
  }

  @override
  String housekeepingNoVisitsInMonth(String month) {
    return 'Im $month wurden keine Besuche erfasst.';
  }

  @override
  String get housekeepingPayments => 'Zahlungen';

  @override
  String housekeepingPaymentsOpen(String month, String total, String pending) {
    return '$month: $total, davon $pending offen';
  }

  @override
  String housekeepingPaymentsAllPaid(String month, String total) {
    return '$month: $total, alles bezahlt';
  }

  @override
  String get housekeepingReport => 'Besuchsbericht';

  @override
  String get housekeepingVisitDate => 'Besuchsdatum';

  @override
  String get housekeepingMinutesWorked => 'Arbeitszeit (Min.)';

  @override
  String get housekeepingComputedAmount => 'Berechneter Betrag';

  @override
  String get housekeepingExtras => 'Extras';

  @override
  String get housekeepingTotal => 'Gesamtbetrag';

  @override
  String get housekeepingPaymentStatus => 'Zahlungsstatus';

  @override
  String get housekeepingReceipt => 'Zahlungsbeleg';

  @override
  String get housekeepingMarkPaid => 'Als bezahlt markieren';

  @override
  String get housekeepingMarkPaidConfirm => 'Besuch als bezahlt markieren?';

  @override
  String get housekeepingMarkPaidDetail =>
      'Zurücknehmen kann das danach nur ein Admin.';

  @override
  String get housekeepingMarkPaidDetailTask =>
      'Die zugehörige Zahlungsaufgabe wird dabei abgehakt. Zurücknehmen kann das danach nur ein Admin.';

  @override
  String get housekeepingEditVisit => 'Besuch bearbeiten';

  @override
  String get housekeepingDeleteVisit => 'Besuch löschen';

  @override
  String get housekeepingVisitSaved => 'Besuch aktualisiert.';

  @override
  String housekeepingVisitPaidNamed(String date) {
    return 'Besuch vom $date bezahlt.';
  }

  @override
  String housekeepingVisitDeletedNamed(String date) {
    return 'Besuch vom $date gelöscht.';
  }

  @override
  String get housekeepingSettledAdminOnly =>
      'Ändern oder löschen nur durch einen Admin';

  @override
  String get housekeepingAmountInvalid =>
      'Bitte einen Betrag von 0 oder mehr eingeben.';

  @override
  String get housekeepingMinutesInvalid =>
      'Bitte die Minuten als ganze Zahl eingeben.';

  @override
  String get housekeepingTabVisits => 'Besuche';

  @override
  String get housekeepingTabChores => 'Arbeiten';

  @override
  String get housekeepingTasks => 'Putzaufgaben';

  @override
  String get housekeepingNoTasks =>
      'Noch keine Aufgaben für die Haushaltshilfe.';

  @override
  String get housekeepingOverdue => 'Überfällig';

  @override
  String get housekeepingDueToday => 'Heute fällig';

  @override
  String housekeepingEveryDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: 'Alle $days Tage',
      one: 'Jeden Tag',
    );
    return '$_temp0';
  }

  @override
  String housekeepingCompleteTask(String name) {
    return '$name erledigen';
  }

  @override
  String housekeepingTaskDone(String name) {
    return '„$name“ erledigt.';
  }

  @override
  String get housekeepingTaskUndone => 'Erledigung zurückgesetzt';

  @override
  String get housekeepingAddTask => 'Aufgabe hinzufügen';

  @override
  String get housekeepingEditTask => 'Aufgabe bearbeiten';

  @override
  String get housekeepingDeleteTask => 'Aufgabe löschen';

  @override
  String get housekeepingTaskName => 'Aufgabe';

  @override
  String get housekeepingTaskNameHint => 'Beispiel: Badezimmer reinigen';

  @override
  String get housekeepingTaskArea => 'Bereich';

  @override
  String get housekeepingTaskAreaHint => 'Beispiel: Bad';

  @override
  String get housekeepingTaskFrequency => 'Häufigkeit in Tagen';

  @override
  String get housekeepingTaskFieldMissing => 'Bitte ausfüllen.';

  @override
  String get housekeepingTaskFrequencyInvalid =>
      'Bitte eine ganze Zahl ab 1 eingeben.';

  @override
  String get housekeepingTaskCreated =>
      'Aufgabe für die Haushaltshilfe erstellt.';

  @override
  String get housekeepingTaskSaved => 'Aufgabe aktualisiert';

  @override
  String housekeepingTaskDeleted(String name) {
    return '„$name“ gelöscht.';
  }

  @override
  String get housekeepingTaskTemplates => 'Vorgeschlagene Aufgaben';

  @override
  String get housekeepingTaskTemplatesHint =>
      'Ein Tipp fügt die Aufgabe hinzu.';

  @override
  String get housekeepingOwnTask => 'Eigene Aufgabe hinzufügen';

  @override
  String get housekeepingTemplateCleanBathrooms => 'Bäder reinigen';

  @override
  String get housekeepingTemplateCleanBathroomsArea => 'Bäder';

  @override
  String get housekeepingTemplateMopKitchenFloor => 'Küchenboden wischen';

  @override
  String get housekeepingTemplateMopKitchenFloorArea => 'Küche';

  @override
  String get housekeepingTemplateDustLivingRoom => 'Wohnzimmer abstauben';

  @override
  String get housekeepingTemplateDustLivingRoomArea => 'Wohnzimmer';

  @override
  String get housekeepingTemplateChangeBedLinens => 'Bettwäsche wechseln';

  @override
  String get housekeepingTemplateChangeBedLinensArea => 'Schlafzimmer';

  @override
  String get housekeepingTemplateCleanRefrigerator => 'Kühlschrank reinigen';

  @override
  String get housekeepingTemplateCleanRefrigeratorArea => 'Küche';

  @override
  String get housekeepingTemplateCleanWindows => 'Fenster putzen';

  @override
  String get housekeepingTemplateCleanWindowsArea => 'Ganzes Haus';

  @override
  String get housekeepingTemplateDeepCleanOven => 'Backofen gründlich reinigen';

  @override
  String get housekeepingTemplateDeepCleanOvenArea => 'Küche';

  @override
  String get housekeepingTemplateWashOutdoor => 'Balkon/Terrasse waschen';

  @override
  String get housekeepingTemplateWashOutdoorArea => 'Außenbereich';

  @override
  String get housekeepingSupply => 'Produkt fehlt';

  @override
  String get housekeepingSupplyName => 'Produktname';

  @override
  String get housekeepingSupplyHint => 'Was fehlt?';

  @override
  String get housekeepingSupplyQuantity => 'Menge (optional)';

  @override
  String get housekeepingSupplyAdd => 'Auf die Einkaufsliste';

  @override
  String get housekeepingSupplyAdded => 'Zur Einkaufsliste hinzugefügt.';

  @override
  String get housekeepingFailNoShopping =>
      'Dafür fehlt dir das Recht, die Einkaufsliste zu ändern.';

  @override
  String get housekeepingMaintenance => 'Wartung';

  @override
  String get housekeepingNoMaintenance => 'Noch nichts zu reparieren notiert.';

  @override
  String get housekeepingAddMaintenance => 'Eintrag hinzufügen';

  @override
  String get housekeepingMaintenanceDescription =>
      'Was ist kaputt oder zu tun?';

  @override
  String get housekeepingMaintenanceAdded => 'Eintrag gespeichert.';

  @override
  String get housekeepingMaintenancePhoto => 'Foto zum Eintrag';

  @override
  String get recipeAdd => 'Rezept hinzufügen';

  @override
  String get recipeEdit => 'Rezept bearbeiten';

  @override
  String get recipesEmptyTitle => 'Noch keine Rezepte';

  @override
  String get recipesEmptyDescription =>
      'Speichere Rezepte mit Zutaten, Notizen und Link.';

  @override
  String get recipeTitlePlaceholder => 'z. B. Pasta Carbonara';

  @override
  String get recipeName => 'Name';

  @override
  String get recipeNameRequired => 'Name ist erforderlich';

  @override
  String get recipeNotes => 'Notizen';

  @override
  String get recipeUrl => 'Rezept-Link';

  @override
  String get recipeIngredients => 'Zutaten';

  @override
  String recipeTransferred(int count, String list) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Zutaten auf $list übernommen.',
      one: '$count Zutat auf $list übernommen.',
    );
    return '$_temp0';
  }

  @override
  String recipeTransferSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count standen schon darauf.',
      one: '$count stand schon darauf.',
    );
    return '$_temp0';
  }

  @override
  String get recipeTransferAllPresent =>
      'Alle Zutaten stehen schon auf der Liste.';

  @override
  String get recipeTransferUndone => 'Von der Einkaufsliste entfernt.';

  @override
  String get recipeNoIngredients => 'Dieses Rezept hat keine Zutaten.';

  @override
  String get recipeNoLists => 'Es gibt noch keine Einkaufsliste.';

  @override
  String get recipeCreateList => 'Neue Liste erstellen';

  @override
  String get recipeToShopping => 'Auf die Einkaufsliste';

  @override
  String get recipeWhichList => 'Auf welche Liste?';

  @override
  String get recipeOpenLink => 'Rezept-Link öffnen';

  @override
  String get recipeCreated => 'Rezept gespeichert.';

  @override
  String get recipeUpdated => 'Rezept aktualisiert.';

  @override
  String get recipeDeleted => 'Rezept gelöscht.';

  @override
  String get recipeDuplicate => 'Duplizieren';

  @override
  String get recipeDuplicated => 'Rezept dupliziert.';

  @override
  String recipeCopyTitle(String title) {
    return '$title (Kopie)';
  }

  @override
  String get recipeEditAction => 'Bearbeiten';

  @override
  String get recipesSearch => 'Rezepte durchsuchen';

  @override
  String get recipesNoHitsTitle => 'Keine Treffer';

  @override
  String get recipesNoHitsDescription => 'Nichts passt zu deiner Suche.';

  @override
  String get recipesSearchReset => 'Suche zurücksetzen';

  @override
  String get recipeSourceAll => 'Alle';

  @override
  String get recipeSourceNative => 'Nativ';

  @override
  String recipeFromService(String service) {
    return 'Aus $service. Geändert wird es dort.';
  }

  @override
  String get recipeMealNone => 'Keine Mahlzeit';

  @override
  String get recipeMealType => 'Mahlzeit';

  @override
  String get recipeMealBreakfast => 'Frühstück';

  @override
  String get recipeMealLunch => 'Mittagessen';

  @override
  String get recipeMealDinner => 'Abendessen';

  @override
  String get recipeMealSnack => 'Snack';

  @override
  String get recipeImage => 'Bild';

  @override
  String get recipeImageRemove => 'Bild entfernen';

  @override
  String get recipeServings => 'Portionen';

  @override
  String get recipeServingsMultiple => 'Menge';

  @override
  String get recipeServingsFewer => 'Weniger Portionen';

  @override
  String get recipeServingsMore => 'Mehr Portionen';

  @override
  String get recipeServingsLess => 'Menge verringern';

  @override
  String get recipeServingsMoreMultiple => 'Menge erhöhen';

  @override
  String recipeServingsTimes(String value) {
    return '× $value';
  }

  @override
  String get recipeServingsHint =>
      'Für so viele Portionen gelten die Mengen. Leer lassen, wenn unbekannt.';

  @override
  String get recipeServingsInvalid => 'Eine ganze Zahl von 1 bis 99.';

  @override
  String recipeIngredientCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Zutaten',
      one: '$count Zutat',
    );
    return '$_temp0';
  }

  @override
  String get recipeAddIngredient => 'Zutat hinzufügen';

  @override
  String get recipeIngredientName => 'Zutat';

  @override
  String get recipeIngredientQuantity => 'Menge';

  @override
  String get recipeIngredientCategory => 'Kategorie';

  @override
  String get recipeRemoveIngredient => 'Zutat entfernen';

  @override
  String get recipeFailMirrored =>
      'Dieses Rezept kommt aus einer verbundenen Rezeptquelle und wird dort geändert.';

  @override
  String get recipeFailGone => 'Dieses Rezept gibt es nicht mehr.';

  @override
  String get recipeFailChanged =>
      'Das Rezept wurde inzwischen geändert. Prüfe die Zutaten und übernimm sie noch einmal.';

  @override
  String get recipeFailReadOnly => 'Du darfst die Rezepte nur ansehen.';

  @override
  String get recipeFailNoAccess =>
      'Du hast keinen Zugriff mehr auf die Rezepte.';

  @override
  String get recipeFailNoShopping =>
      'Dafür fehlt dir das Recht, die Einkaufsliste zu ändern.';

  @override
  String get recipeFailListGone => 'Diese Einkaufsliste gibt es nicht mehr.';

  @override
  String get recipeFailInvalid => 'Der Server nimmt diese Angaben nicht an.';

  @override
  String get mealsPrevWeek => 'Vorherige Woche';

  @override
  String get mealsNextWeek => 'Nächste Woche';

  @override
  String get mealsEmptyTitle => 'Für diese Woche ist noch nichts geplant';

  @override
  String get mealsLoadError => 'Essensplan konnte nicht geladen werden.';

  @override
  String get mealsLoadErrorHint =>
      'Bitte prüfe die Verbindung und versuche es erneut.';

  @override
  String mealsCookNamed(String name) {
    return 'Kocht: $name';
  }

  @override
  String get mealsCook => 'Kocht';

  @override
  String get mealsRecurring => 'Wiederkehrende Mahlzeit';

  @override
  String get mealsWeekly => 'Wöchentlich';

  @override
  String get mealsRepeatUntil => 'Wiederholen bis';

  @override
  String get mealsDate => 'Datum';

  @override
  String get mealsSavedRecipe => 'Gespeichertes Rezept';

  @override
  String get mealsRecipeUrl => 'Rezept-Link';

  @override
  String get mealsOpenRecipe => 'Rezept öffnen';

  @override
  String mealsDayRange(String from, String to) {
    return '$from - $to';
  }

  @override
  String get mealsAllOnList => 'alle auf der Einkaufsliste';

  @override
  String get recipePlannedThisWeek => 'Diese Woche geplant';

  @override
  String get mealsAdd => 'Mahlzeit hinzufügen';

  @override
  String get mealsEditTitle => 'Mahlzeit bearbeiten';

  @override
  String get mealsName => 'Name';

  @override
  String get mealsNamePlaceholder => 'z.B. Spaghetti Bolognese';

  @override
  String get mealsNobody => 'Niemand';

  @override
  String get mealsSeriesHint =>
      'Diese Mahlzeit wiederholt sich wöchentlich. Beim Bearbeiten und Löschen kannst du zwischen diesem Datum und der ganzen Serie wählen.';

  @override
  String get mealsApplyTo => 'Änderung anwenden auf';

  @override
  String get mealsOnlyThisDate => 'Nur dieses Datum';

  @override
  String get mealsWholeSeries => 'Ganze Serie';

  @override
  String get mealsRepeatUntilHint =>
      'Leer lassen, damit die Serie unbegrenzt läuft.';

  @override
  String get mealsRepeatWeekly => 'Wöchentlich wiederholen';

  @override
  String get mealsRepeatWeeklyHint =>
      'Yuvomi legt diese Mahlzeit in zukünftigen Wochen automatisch am gleichen Wochentag an.';

  @override
  String get mealsPickRecipe => 'Rezept auswählen';

  @override
  String get mealsNoRecipe => 'Kein Rezept';

  @override
  String get mealsNotesPlaceholder => 'Optional…';

  @override
  String get mealsUrlPlaceholder => 'https://…';

  @override
  String get mealsMoreDetails => 'Weitere Angaben';

  @override
  String get mealsMoreDetailsHint => 'Rezept, Notizen, Link';

  @override
  String get mealsRepeatEndBeforeDate =>
      'Das Wiederholungs-Ende darf nicht vor dem Datum liegen.';

  @override
  String get mealsSaved => 'Mahlzeit gespeichert.';

  @override
  String get mealsUpdated => 'Mahlzeit aktualisiert.';

  @override
  String get mealsDeleted => 'Mahlzeit gelöscht.';

  @override
  String get mealsDeleteSeriesTitle => 'Wiederkehrende Mahlzeit löschen';

  @override
  String get mealsDeleteThisAndFollowing => 'Dieses und alle folgenden';

  @override
  String get mealsDeleteWholeSeries => 'Ganze Serie (alle Wochen)';

  @override
  String get mealsSeriesEnded => 'Serie ab diesem Datum beendet.';

  @override
  String get mealsSeriesDeleted => 'Serie gelöscht.';

  @override
  String get mealsWeekToShopping => 'Woche auf die Einkaufsliste';

  @override
  String get mealsNothingToTransfer =>
      'Keine Zutaten, die noch nicht auf einer Liste stehen.';

  @override
  String get mealsSuggestionRecipe => 'Rezept';

  @override
  String get mealsSuggestions => 'Vorschläge';

  @override
  String get recipePlan => 'In den Essensplan';

  @override
  String recipePlanTitle(String name) {
    return '$name einplanen';
  }

  @override
  String recipePlanned(String name, String date) {
    return '$name für $date eingeplant.';
  }

  @override
  String get mealsFailReadOnly => 'Du darfst den Essensplan nur ansehen.';

  @override
  String get mealsFailNoAccess =>
      'Du hast keinen Zugriff mehr auf den Essensplan.';

  @override
  String get mealsFailGone => 'Diese Mahlzeit gibt es nicht mehr.';

  @override
  String get pantrySearch => 'Vorrat durchsuchen';

  @override
  String get pantrySearchNone => 'Kein Artikel gefunden.';

  @override
  String get pantryFilterNone => 'Keine Artikel in dieser Auswahl.';

  @override
  String get pantryEmptyTitle => 'Der Vorrat ist noch leer';

  @override
  String get pantryEmptyDescription =>
      'Trage ein, was im Haus ist - mit Menge, Lagerort und Mindesthaltbarkeit.';

  @override
  String get pantryAddItem => 'Artikel hinzufügen';

  @override
  String get pantryEditItem => 'Artikel bearbeiten';

  @override
  String get pantryNamePlaceholder => 'z. B. Mehl, Type 405';

  @override
  String get pantryQuantity => 'Menge';

  @override
  String get pantryUnit => 'Einheit';

  @override
  String get pantryLocation => 'Lagerort';

  @override
  String get pantryCategory => 'Kategorie';

  @override
  String get pantryExpires => 'Mindestens haltbar bis';

  @override
  String get pantryExpiresHint =>
      'Leer lassen, wenn der Artikel unbegrenzt haltbar ist.';

  @override
  String get pantryMinQuantity => 'Mindestbestand';

  @override
  String get pantryMinQuantityHint =>
      'Gilt für das Produkt als Ganzes: Ergeben alle seine Chargen zusammen diese Menge oder weniger, gilt es als fast leer.';

  @override
  String get pantryNotes => 'Notiz';

  @override
  String get pantryNotesPlaceholder => 'z. B. angebrochen';

  @override
  String get pantryMoreDetailsHint => 'Mindestbestand, Notizen';

  @override
  String get pantryCreated => 'Artikel hinzugefügt.';

  @override
  String get pantryUpdated => 'Artikel aktualisiert.';

  @override
  String get pantryDeleted => 'Artikel gelöscht.';

  @override
  String get pantryUnlocated => 'Ohne Lagerort';

  @override
  String get pantryManageLocations => 'Lagerorte verwalten';

  @override
  String get pantryManageLocationsHint =>
      'Lagerorte umbenennen, ergänzen oder neu sortieren. Artikel eines gelöschten Ortes behalten ihren Bestand.';

  @override
  String get pantryAddLocation => 'Neuer Lagerort';

  @override
  String pantryLocationDeleteTitle(String name) {
    return 'Lagerort „$name“ löschen?';
  }

  @override
  String get pantryLocationDeleteDetail =>
      'Vorräte an diesem Lagerort bleiben erhalten, stehen danach aber ohne Lagerort da und müssen neu zugeordnet werden. Der letzte Lagerort lässt sich nicht löschen.';

  @override
  String get pantryLocationName => 'Neuer Name';

  @override
  String get pantryFilterAll => 'Alle';

  @override
  String get pantryFilterExpired => 'Abgelaufen';

  @override
  String get pantryFilterSoon => 'Läuft bald ab';

  @override
  String get pantryFilterLow => 'Fast leer';

  @override
  String get pantryExpiredYesterday => 'Gestern abgelaufen';

  @override
  String pantryExpiredDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Vor $count Tagen abgelaufen',
      one: 'Vor $count Tag abgelaufen',
    );
    return '$_temp0';
  }

  @override
  String get pantryExpiresToday => 'Läuft heute ab';

  @override
  String get pantryExpiresTomorrow => 'Läuft morgen ab';

  @override
  String pantryExpiresDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Noch $count Tage',
      one: 'Noch $count Tag',
    );
    return '$_temp0';
  }

  @override
  String get pantryBadgeLow => 'Fast leer';

  @override
  String get pantryBadgeOut => 'Leer';

  @override
  String pantryBestBefore(String date) {
    return 'MHD $date';
  }

  @override
  String get pantryNoBestBefore => 'Ohne MHD';

  @override
  String get pantryErrorHasStock =>
      'Dieses Produkt ist wieder vorrätig und wurde nicht gelöscht.';

  @override
  String pantryProductTotal(String quantity) {
    return '$quantity insgesamt';
  }

  @override
  String pantryMinimumShort(String quantity) {
    return 'mind. $quantity';
  }

  @override
  String pantryProductPlaces(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Orte',
      one: '$count Ort',
    );
    return '$_temp0';
  }

  @override
  String pantryProductBatches(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Chargen',
      one: '$count Charge',
    );
    return '$_temp0';
  }

  @override
  String get pantryIncrease => 'Menge erhöhen';

  @override
  String get pantryDecrease => 'Menge verringern';

  @override
  String get pantryToShoppingAll => 'Alles auf die Einkaufsliste';

  @override
  String pantryBulkPill(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Artikel fast leer',
      one: '1 Artikel fast leer',
    );
    return '$_temp0';
  }

  @override
  String pantryToShoppingDone(int count, String list) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Artikel auf $list übernommen.',
      one: '$count Artikel auf $list übernommen.',
    );
    return '$_temp0';
  }

  @override
  String get pantryToShoppingNone =>
      'Alles steht bereits auf der Einkaufsliste.';

  @override
  String get pantryLocPantry => 'Vorratsschrank';

  @override
  String get pantryLocFridge => 'Kühlschrank';

  @override
  String get pantryLocFreezer => 'Gefrierschrank';

  @override
  String get pantryLocCellar => 'Keller';

  @override
  String get pantryLocOther => 'Sonstiges';

  @override
  String get pantryUnitPcs => 'Stück';

  @override
  String get pantryUnitPkgOne => 'Packung';

  @override
  String get pantryUnitPkgOther => 'Packungen';

  @override
  String get pantryUnitCanOne => 'Dose';

  @override
  String get pantryUnitCanOther => 'Dosen';

  @override
  String get pantryUnitBottleOne => 'Flasche';

  @override
  String get pantryUnitBottleOther => 'Flaschen';

  @override
  String get pantryUnitJarOne => 'Glas';

  @override
  String get pantryUnitJarOther => 'Gläser';

  @override
  String get pantryUnitBagOne => 'Beutel';

  @override
  String get pantryUnitBagOther => 'Beutel';

  @override
  String get pantryErrorLocationGone => 'Diesen Lagerort gibt es nicht mehr.';

  @override
  String get pantryErrorLocationExists =>
      'Diesen Lagerort gibt es schon. Wähle einen anderen Namen.';

  @override
  String get pantryErrorLocationLast =>
      'Der letzte Lagerort lässt sich nicht löschen. Lege zuerst einen anderen an.';

  @override
  String get pantryFailReadOnly => 'Du darfst den Vorrat nur ansehen.';

  @override
  String get pantryFailNoAccess =>
      'Du hast keinen Zugriff mehr auf den Vorrat.';

  @override
  String get pantryFailGone => 'Diesen Artikel gibt es nicht mehr.';

  @override
  String get pantryFailChanged =>
      'Der Artikel wurde inzwischen geändert. Du siehst jetzt den neuen Stand.';

  @override
  String get pantryQuantityInvalid => 'Bitte eine Menge ab 0 eingeben.';

  @override
  String kitchenShoppingOpen(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count offene Artikel',
      one: '$count offener Artikel',
    );
    return '$_temp0';
  }

  @override
  String kitchenPantryAttention(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Artikel brauchen Aufmerksamkeit',
      one: '$count Artikel braucht Aufmerksamkeit',
    );
    return '$_temp0';
  }

  @override
  String get pantryImportAction => 'In den Vorrat';

  @override
  String get pantryImportTitle => 'In den Vorrat übernehmen';

  @override
  String pantryImportIntro(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count eingekaufte Artikel werden in den Vorrat übernommen. Menge, Einheit und Lagerort lassen sich hier noch anpassen.',
      one:
          '$count eingekaufter Artikel wird in den Vorrat übernommen. Menge, Einheit und Lagerort lassen sich hier noch anpassen.',
    );
    return '$_temp0';
  }

  @override
  String get pantryImportAllTo => 'Alle nach';

  @override
  String get pantryImportAllToPick => 'Ort wählen …';

  @override
  String get pantryImportClear => 'Artikel von der Einkaufsliste entfernen';

  @override
  String get pantryImportApply => 'Übernehmen';

  @override
  String pantryImportDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Artikel in den Vorrat übernommen.',
      one: '$count Artikel in den Vorrat übernommen.',
    );
    return '$_temp0';
  }

  @override
  String pantryImportDoneAt(int count, String location) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Artikel in $location übernommen.',
      one: '$count Artikel in $location übernommen.',
    );
    return '$_temp0';
  }

  @override
  String get pantryImportNothing =>
      'Es wurde nichts in den Vorrat übernommen. Öffne „In den Vorrat“ erneut und prüfe die Mengen.';

  @override
  String get pantryImportQuantityInvalid => 'Bitte eine Menge über 0 eingeben.';

  @override
  String pantryImportQuantityOf(String name) {
    return 'Menge: $name';
  }

  @override
  String recipeLinkOpen(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Zutaten mit dem Vorrat verknüpfen',
      one: '$count Zutat mit dem Vorrat verknüpfen',
    );
    return '$_temp0';
  }

  @override
  String recipeLinkAction(String name) {
    return '$name mit dem Vorrat verknüpfen';
  }

  @override
  String get recipeLinkBulkTitle => 'Zutaten mit dem Vorrat verknüpfen';

  @override
  String get recipeLinkBulkHint =>
      'Wähle für jede Zutat aus deinem Vorrat, was sie meint. Yuvomi rät nichts - es gilt nur, was du hier bestätigst.';

  @override
  String recipeLinkTitle(String name) {
    return '$name verknüpfen';
  }

  @override
  String get recipeLinkHint =>
      'Wähle aus deinem Vorrat, was diese Zutat meint. Yuvomi rät nichts - es gilt nur, was du hier bestätigst.';

  @override
  String get recipeLinkLabel => 'Im Vorrat';

  @override
  String get recipeLinkNone => 'Nicht verknüpft';

  @override
  String get recipeLinkEmpty => 'Dein Vorrat ist noch leer.';

  @override
  String get recipeLinkSaved => 'Verknüpfung gespeichert.';

  @override
  String get recipeLinkCleared => 'Verknüpfung gelöst.';

  @override
  String get recipeLinkClose => 'Schließen';

  @override
  String get recipeFailNoPantry =>
      'Dafür fehlt dir das Schreibrecht am Vorrat.';

  @override
  String get recipeFailIngredientGone =>
      'Diese Zutat steht nicht mehr im Rezept.';

  @override
  String get recipeFailPantryRowGone =>
      'Die gewählte Zeile im Vorrat gibt es nicht mehr.';

  @override
  String get adminSignInAction => 'Verwaltung anmelden';

  @override
  String get barTitle => 'Untere Leiste';

  @override
  String get barHint =>
      'Wähle drei Ziele, die in der unteren Leiste zwischen „Heute“ und „Mehr“ stehen. Die Wahl gilt auch in der Web-App.';

  @override
  String barPlace(int position) {
    return 'Position $position';
  }

  @override
  String get adminOpenWithApp => 'Offen, bis die App sich sperrt';

  @override
  String get adminHoldWithApp =>
      'Solange die App entsperrt ist. Die App-Sperre öffnet die Verwaltung mit und sperrt sie mit der App.';

  @override
  String get adminStrictTitle => 'Nur Fingerabdruck oder Gesicht';

  @override
  String get adminStrictHint =>
      'Die Gerätesperre (PIN, Muster, Passwort) öffnet die Verwaltung dann nicht und bestätigt keine Buchung.';

  @override
  String get adminStrictNone =>
      'Dafür muss am Gerät ein Fingerabdruck oder ein Gesicht eingerichtet sein.';

  @override
  String get adminStrictGone =>
      'Am Gerät ist kein Fingerabdruck und kein Gesicht mehr eingerichtet. Richte eines ein, oder melde die Verwaltung mit dem Passwort an: Dann lässt sich das hier ausschalten.';

  @override
  String get adminHoldWithAppStrict =>
      'Solange die App entsperrt ist. Die Verwaltung fragt selbst nach Fingerabdruck oder Gesicht und sperrt sich mit der App.';

  @override
  String get appLockAdminHint =>
      'Ist die Verwaltung angemeldet, öffnet dieselbe Abfrage auch sie. Sie bleibt offen, bis die App sich sperrt.';

  @override
  String get appLockAdminHintStrict =>
      'Die Verwaltung öffnet diese Abfrage nicht mit: Sie nimmt nur Fingerabdruck oder Gesicht. Einmal offen, bleibt sie es, bis die App sich sperrt.';

  @override
  String get moneyHouseholdLocked =>
      'Die Guthaben aller Konten zeigt die Verwaltung.';

  @override
  String get moneyHouseholdManage => 'Verwalten';

  @override
  String get moneyHouseholdEmpty =>
      'Eröffne ein Konto für ein Kind, um sein Taschengeld hier zu führen, nach Plan gutgeschrieben.';

  @override
  String get rewardRedeemMember => 'Mitglied';

  @override
  String rewardRedeemForDone(String reward, String person) {
    return '„$reward“ für $person eingelöst.';
  }

  @override
  String rewardRedeemForPending(String person) {
    return 'Anfrage für $person gestellt. Sie wartet auf Zustimmung.';
  }

  @override
  String rewardRedeemForNotParticipating(String person) {
    return '$person nimmt nicht an den Belohnungen teil; nichts eingelöst.';
  }

  @override
  String get rewardRedeemForNeedsAdmin =>
      'Zum Einlösen für andere melde zuerst die Verwaltung an (Mehr → Verwaltung).';

  @override
  String taskDoneByPick(String title) {
    return 'Wer hat „$title“ erledigt?';
  }

  @override
  String taskDoneByToast(String name) {
    return 'Erledigt von $name.';
  }

  @override
  String get taskDoneByMenuItem => 'Erledigt von …';

  @override
  String get housekeepingMarkUnpaid => 'Zahlung zurücknehmen';

  @override
  String get housekeepingMarkUnpaidConfirm => 'Zahlung zurücknehmen?';

  @override
  String get housekeepingMarkUnpaidConfirmDetail =>
      'Der Besuch gilt wieder als ausstehend. Eine zugehörige Zahlungsaufgabe wird wieder geöffnet.';

  @override
  String housekeepingVisitUnpaidNamed(String date) {
    return 'Zahlung für den Besuch vom $date zurückgenommen.';
  }

  @override
  String get housekeepingSettledNeedsAdmin =>
      'Dazu melde zuerst die Verwaltung an (Mehr → Verwaltung).';

  @override
  String get housekeepingAddWorker => 'Haushaltshilfe hinzufügen';

  @override
  String get housekeepingEditWorker => 'Haushaltshilfe bearbeiten';

  @override
  String get housekeepingWorkerName => 'Name';

  @override
  String get housekeepingWorkerUsername => 'Benutzername';

  @override
  String get housekeepingWorkerBirthDate => 'Geburtstag';

  @override
  String get housekeepingCalendarColor => 'Kalenderfarbe';

  @override
  String get housekeepingProfileColor => 'Profilfarbe';

  @override
  String get housekeepingWorkerMore => 'Weitere Angaben';

  @override
  String get housekeepingWorkerMoreHint =>
      'Kontakt, Geburtstag, Farben, Notizen';

  @override
  String get housekeepingWorkerSaved =>
      'Profil der Haushaltshilfe gespeichert.';

  @override
  String get housekeepingNoWorkerHintAdmin =>
      'Profil anlegen, um Kontakte, Tagessatz und Zahlungsrhythmus festzulegen.';

  @override
  String get housekeepingWorkerUsernameHint =>
      'Frei lassen, dann vergibt der Server einen.';

  @override
  String get housekeepingReceiptUpload => 'Zahlungsbeleg hochladen';

  @override
  String get housekeepingReceiptUploadHint =>
      'Füge einen Zahlungsbeleg hinzu. Er erscheint anschließend in Dokumente.';

  @override
  String housekeepingReceiptDocumentName(String name, String date) {
    return 'Beleg - $name - $date';
  }

  @override
  String housekeepingReceiptDocumentDescription(String name, String date) {
    return 'Zahlungsbeleg für den Besuch von $name am $date.';
  }

  @override
  String get housekeepingReceiptPrivate => 'Anhang vorhanden (privat)';

  @override
  String get housekeepingReceiptFolder => 'Haushaltshilfe';

  @override
  String get housekeepingReceiptDrop => 'Datei abwählen';

  @override
  String get householdOptionsTitle => 'Haushaltsoptionen';

  @override
  String get householdOptionsEntryHint =>
      'App-Name, Budget, Zyklus, Haushaltshilfe, Aufgaben, Schichtplan und Termindauer';

  @override
  String get householdOptionsNeedsAdmin =>
      'Haushaltsoptionen stellt ein Admin mit angemeldeter Verwaltung ein (Mehr → Verwaltung).';

  @override
  String get householdOptionsBudgetLabel =>
      'Persönliche Budgets mit geteilten Einträgen aktivieren';

  @override
  String get householdOptionsBudgetHint =>
      'Persönliche Budgets: Jedes Mitglied hat eigene private Einträge und teilt nur, was den ganzen Haushalt betrifft.';

  @override
  String get householdOptionsBudgetSaved => 'Budget-Modus gespeichert';

  @override
  String get householdOptionsCycleLabel => 'Zyklus im Haushalt anbieten';

  @override
  String get householdOptionsCycleHint =>
      'Blendet den Bereich Zyklus im Gesundheitsmodul für alle Familienmitglieder ein oder aus.';

  @override
  String get householdOptionsCycleSaved => 'Zyklus-Einstellung gespeichert.';

  @override
  String get householdOptionsPaymentTasksLabel =>
      'Bei jedem Einchecken eine Zahlungsaufgabe erstellen';

  @override
  String get householdOptionsPaymentTasksHint =>
      'Wenn aktiviert, wird bei jedem Einchecken eine Aufgabe zur Bezahlung der Haushaltshilfe erstellt. Das Erledigen dieser Aufgabe markiert den Besuch als bezahlt. Diese Aufgabe sehen nur die Person, die eincheckt, und die Administratoren.';

  @override
  String get householdOptionsPaymentTasksSaved =>
      'Einstellung für Haushaltshilfe-Zahlungen gespeichert.';

  @override
  String get householdOptionsSubtasksLabel =>
      'Unteraufgaben in Aufgaben aufgeklappt lassen';

  @override
  String get householdOptionsSubtasksHint =>
      'Lege fest, ob Unteraufgaben standardmäßig aufgeklappt angezeigt werden.';

  @override
  String get householdOptionsSubtasksSaved =>
      'Anzeigeeinstellung für Unteraufgaben gespeichert.';

  @override
  String get householdOptionsTemplatesTitle => 'Schnellstart-Vorlagen';

  @override
  String get householdOptionsTemplatesHint =>
      'Welche Vorlagen der Schnellstart bei den Schichtarten anbietet. Angelegte Schichtarten bleiben unabhängig davon bestehen und lassen sich jederzeit umbenennen oder löschen.';

  @override
  String get householdOptionsTemplatesSaved =>
      'Schnellstart-Vorlagen gespeichert.';

  @override
  String get householdOptionsTemplateWork => 'Arbeit';

  @override
  String get householdOptionsTemplateSchool => 'Schule';

  @override
  String get householdOptionsTemplateUniversity => 'Universität';

  @override
  String get householdOptionsEventLengthLabel => 'Standard-Termindauer';

  @override
  String get householdOptionsEventLengthHint =>
      'Lege fest, wie lang neue Termine standardmäßig dauern. Das Ende wird beim Anlegen automatisch berechnet.';

  @override
  String get householdOptionsEventLengthSaved =>
      'Standard-Termindauer gespeichert.';

  @override
  String householdOptionsMinutes(int count) {
    return '$count Min.';
  }

  @override
  String get mealTypesTitle => 'Mahlzeiten';

  @override
  String get mealTypesMenu => 'Mahlzeiten anpassen';

  @override
  String get mealTypesHousehold =>
      'Gilt für den ganzen Haushalt. Alle Mitglieder können es ändern.';

  @override
  String get mealTypesShownLabel => 'Sichtbare Mahlzeiten';

  @override
  String get mealTypesShownHint =>
      'Nur ausgewählte Mahlzeit-Typen werden im Essensplan angezeigt.';

  @override
  String get mealTypesSaved => 'Essensplan-Einstellungen gespeichert.';

  @override
  String get mealTypesMinOne => 'Mindestens ein Mahlzeit-Typ muss aktiv sein.';

  @override
  String get mealTypeNamesLabel => 'Eigene Namen';

  @override
  String get mealTypeNamesHint =>
      'Wie dein Haushalt die vier Mahlzeiten nennt. Leer lassen für den eingebauten Namen. Der Name gilt in jeder Sprache so, wie du ihn eintippst.';

  @override
  String get mealTypeNamesSaved => 'Namen gespeichert.';

  @override
  String get mealTypeNamesSave => 'Namen speichern';

  @override
  String get inviteInBrowser =>
      'Das ist ein Einladungslink. Öffne ihn im Browser und richte dort dein Konto ein. Danach meldest du dich hier an.';

  @override
  String get calendarExportEnable => 'Export aktivieren';

  @override
  String get calendarExportCopy => 'Exportlink kopieren';

  @override
  String get calendarExportCopied => 'Exportlink kopiert';

  @override
  String get calendarExportsTitle => 'Kalender exportieren';

  @override
  String get calendarExportsHint =>
      'Ein exportierter Kalender hat eine eigene Adresse, die Kalender-Apps abonnieren können, schreibgeschützt und ohne Anmeldung. Wer den Link hat, sieht alle Termine dieses Kalenders.';

  @override
  String get calendarExportsNeedsAdmin =>
      'Kalender-Exporte verwaltet ein Admin mit angemeldeter Verwaltung (Mehr → Verwaltung).';

  @override
  String get calendarExportsAdminOnly =>
      'Kalender exportieren kann nur ein Admin. Deine Verwaltung hat keine Admin-Rechte.';

  @override
  String get immichTitle => 'Immich';

  @override
  String get immichEntry =>
      'Einen Immich-Server für den Foto-Bildschirmschoner verbinden.';

  @override
  String get immichPurpose =>
      'Zeigt einen Bildschirmschoner mit Fotos aus Immich, wenn ein Gerät eine Weile nicht benutzt wird; die Wartezeit legt jedes Gerät unter Darstellung fest. Der API-Schlüssel verbleibt auf dem Yuvomi-Server.';

  @override
  String get immichServerUrl => 'URL des Immich-Servers';

  @override
  String get immichApiKey => 'API-Schlüssel';

  @override
  String get immichApiKeyKeep =>
      'Leer lassen, um den gespeicherten API-Schlüssel beizubehalten.';

  @override
  String get immichAlbumId => 'Album-ID (optional)';

  @override
  String get immichAlbumHint =>
      'Leer lassen, um zufällige Fotos aus der gesamten Bibliothek auszuwählen.';

  @override
  String get immichTest => 'Verbindung testen';

  @override
  String get immichSaved => 'Immich-Konfiguration gespeichert.';

  @override
  String get immichSaveFailed =>
      'Die Immich-Konfiguration konnte nicht gespeichert werden.';

  @override
  String get immichTestOk => 'Verbindung zu Immich erfolgreich hergestellt.';

  @override
  String get immichTestFailed =>
      'Die Verbindung zu Immich konnte nicht geprüft werden.';

  @override
  String get immichErrorUrlInvalid =>
      'Die Server-URL ist ungültig. Sie muss mit http:// oder https:// beginnen.';

  @override
  String get immichErrorAlbumIdInvalid =>
      'Die Album-ID ist ungültig. Sie steht in Immich in der Adresse des Albums.';

  @override
  String get immichErrorApiKeyInvalid =>
      'Der API-Schlüssel ist zu lang. Den Schlüssel in Immich erneut kopieren.';

  @override
  String get immichErrorNotConfigured =>
      'Für den Test fehlen die Server-URL oder der API-Schlüssel.';

  @override
  String get immichErrorApiKeyRejected =>
      'Immich lehnt den API-Schlüssel ab. Vielleicht ist er abgelaufen, widerrufen oder ihm fehlt eine Berechtigung.';

  @override
  String immichErrorStatus(int status) {
    return 'Immich hat mit einem Fehler geantwortet (Status $status). Die Server-URL prüfen oder später erneut versuchen.';
  }

  @override
  String get immichErrorUnreachable =>
      'Immich ist nicht erreichbar. Die Server-URL prüfen und ob Immich läuft.';

  @override
  String get immichConfigured =>
      'Server-URL und API-Schlüssel sind gespeichert.';

  @override
  String get immichNotConfigured =>
      'Noch nicht eingerichtet: Es fehlen Server-URL oder API-Schlüssel.';

  @override
  String get immichNeedsAdmin =>
      'Immich verbindet ein Admin mit angemeldeter Verwaltung (Mehr → Verwaltung).';

  @override
  String get itemListLabel => 'Liste';

  @override
  String shoppingItemMoved(String name, String list) {
    return '„$name“ steht jetzt auf „$list“.';
  }

  @override
  String get taskCountdownToggle => 'Auf der Übersicht herunterzählen';

  @override
  String get taskCountdownHint =>
      'Zeigt auf der Übersicht, wie lange es noch dauert. Wiederholt sich die Aufgabe ab Erledigung, beginnt der Countdown danach von vorn.';

  @override
  String get taskCountdownNeedsDue =>
      'Ohne Fälligkeitsdatum gibt es nichts, worauf gezählt werden kann.';

  @override
  String get graceDaysLabel => 'Nachfrist in Tagen';

  @override
  String get graceDaysHint =>
      'Ein abgelaufener Countdown steht danach noch so viele Tage in der Übersicht - weil er zuoberst sortiert wird, drängt eine lange Nachfrist anstehende Termine aus den sichtbaren Zeilen.';

  @override
  String graceDaysInvalid(int max) {
    return 'Bitte eine ganze Zahl zwischen 0 und $max eingeben.';
  }

  @override
  String get graceDaysSaved => 'Nachfrist gespeichert.';

  @override
  String get taskSearchHint => 'Aufgaben durchsuchen';

  @override
  String get taskSearchClear => 'Suche leeren';

  @override
  String get taskFilterOpen => 'Filter öffnen';

  @override
  String get taskFilterShow => 'Anzeigen';

  @override
  String get taskFilterDueToday => 'Bis heute fällig';

  @override
  String get taskFilterStatus => 'Status';

  @override
  String get taskFilterPerson => 'Person';

  @override
  String get taskFilterReset => 'Filter zurücksetzen';

  @override
  String get taskFilterNoMatch => 'Keine Treffer';

  @override
  String get taskFilterNoMatchHint =>
      'Nichts passt zu deiner Suche und den Filtern.';

  @override
  String get taskSearchOpen => 'Aufgaben durchsuchen';

  @override
  String get taskFilterTitle => 'Filter';

  @override
  String taskFiltersActive(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Filter aktiv',
      one: '1 Filter aktiv',
    );
    return '$_temp0';
  }

  @override
  String get taskBulkSelect => 'Mehrfachauswahl';

  @override
  String get taskBulkMarkDone => 'Erledigen';

  @override
  String get taskBulkMarkOpen => 'Offen';

  @override
  String get taskBulkArchive => 'Archivieren';

  @override
  String get taskBulkDelete => 'Löschen';

  @override
  String get taskBulkFinish => 'Fertig';

  @override
  String get taskBulkStatusChanged => 'Status geändert.';

  @override
  String get taskBulkArchived => 'Aufgaben archiviert.';

  @override
  String get taskBulkDeleted => 'Aufgaben gelöscht.';

  @override
  String get taskBulkTagAdd => 'Tag hinzufügen';

  @override
  String get taskBulkTagRemove => 'Tag entfernen';

  @override
  String get taskBulkTagsLabel => 'Tags';

  @override
  String taskBulkCount(int count) {
    return '$count ausgewählt';
  }

  @override
  String taskBulkDeleteAsk(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Aufgaben löschen?',
      one: '1 Aufgabe löschen?',
    );
    return '$_temp0';
  }

  @override
  String taskBulkTagHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Wird auf $count ausgewählte Aufgaben angewendet.',
      one: 'Wird auf 1 ausgewählte Aufgabe angewendet.',
    );
    return '$_temp0';
  }

  @override
  String taskBulkTagsUpdated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Aufgaben aktualisiert',
      one: '1 Aufgabe aktualisiert',
    );
    return '$_temp0';
  }

  @override
  String taskBulkSkippedLocked(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count gesperrte Aufgaben übersprungen.',
      one: '1 gesperrte Aufgabe übersprungen.',
    );
    return '$_temp0';
  }

  @override
  String get calendarFilters => 'Filter';

  @override
  String get calendarFiltersPeople => 'Personen';

  @override
  String get calendarAssignedToMe => 'Mir zugewiesen';

  @override
  String get calendarFilterUnassigned => 'Nicht zugewiesen';

  @override
  String get calendarFilterReset => 'Filter zurücksetzen';

  @override
  String get calendarListEmptyFiltered =>
      'Für diesen Filter gibt es keinen kommenden Termin.';

  @override
  String get calendarFiltersLayers => 'Ebenen';

  @override
  String get calendarToggleHolidays => 'Feiertage';

  @override
  String get calendarToggleSchool => 'Schulferien';

  @override
  String get calendarToggleBirthdays => 'Geburtstage';

  @override
  String get calendarLayerSchedule => 'Schichtplan';

  @override
  String get calendarLayerWaste => 'Entsorgung';

  @override
  String calendarLayerEntry(String layer, String entry) {
    return '$layer: $entry';
  }

  @override
  String get mealsSaveAsRecipe => 'Als Rezept speichern';

  @override
  String get mealsRandomize => 'Plan zufällig füllen';

  @override
  String get mealsRandomizeTitle => 'Essensplan zufällig füllen';

  @override
  String get mealsRandomizeReplace => 'Vorhandene Mahlzeiten ersetzen';

  @override
  String get mealsRandomizeWeekFull =>
      'Die sichtbare Woche ist bereits vollständig belegt.';

  @override
  String get mealsRandomizeNoRecipes =>
      'Für die aktuelle Woche sind keine passenden Rezepte verfügbar.';

  @override
  String mealsRandomizePreview(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Füllt $count freie Mahlzeiten.',
      one: 'Füllt 1 freie Mahlzeit.',
    );
    return '$_temp0';
  }

  @override
  String mealsRandomizePreviewReplace(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Überschreibt $count bestehende.',
      one: 'Überschreibt 1 bestehende.',
    );
    return '$_temp0';
  }

  @override
  String mealsRandomizeDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Mahlzeiten geplant.',
      one: '1 Mahlzeit geplant.',
    );
    return '$_temp0';
  }

  @override
  String get contactsSelect => 'Auswählen';

  @override
  String get contactsSelectAll => 'Alle auswählen';

  @override
  String contactsSelected(int count) {
    return '$count ausgewählt';
  }

  @override
  String get contactsSelectFinish => 'Auswahl beenden';

  @override
  String contactsDeleteSelected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Kontakte löschen?',
      one: '1 Kontakt löschen?',
    );
    return '$_temp0';
  }

  @override
  String contactsDeletedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Kontakte gelöscht',
      one: '1 Kontakt gelöscht',
    );
    return '$_temp0';
  }

  @override
  String get contactAddToBirthdays => 'Zu Geburtstagen hinzufügen';

  @override
  String get contactAddedToBirthdays => 'Zu Geburtstagen hinzugefügt.';

  @override
  String get contactLinkedToBirthday => 'Mit dem Geburtstag verknüpft.';

  @override
  String get contactBirthdaySuggest =>
      'Ein Geburtstag heißt genauso, ist aber nicht verknüpft.';

  @override
  String contactBirthdaySuggestDate(String name) {
    return 'Mit $name verknüpfen? Gleicher Geburtstag, anderer Name.';
  }

  @override
  String get budgetToSplit => 'In geteilte Ausgaben übernehmen';

  @override
  String get splitChooseGroup => 'In welche Gruppe?';

  @override
  String get budgetExpensesOnly => 'Nur Ausgaben';

  @override
  String get budgetExpensesOnlyHint =>
      'Nur Ausgaben anzeigen, Einnahmen und Saldo ausblenden';

  @override
  String get budgetGroupByResponsible => 'Nach Zuständigen';

  @override
  String get budgetResponsibleNobody => 'Niemand zuständig';

  @override
  String budgetResponsibleFilterTo(String name) {
    return 'Nur Buchungen von $name';
  }

  @override
  String get budgetClearResponsibleFilter => 'Zuständigen-Filter aufheben';

  @override
  String budgetFilterEmptyTitle(String filter) {
    return 'Keine Buchungen für $filter';
  }

  @override
  String get loginForgotPassword => 'Passwort vergessen?';

  @override
  String get forgotPasswordTitle => 'Passwort zurücksetzen';

  @override
  String get forgotPasswordIntro =>
      'Gib deinen Benutzernamen oder deine E-Mail-Adresse ein. Wir senden dir einen Link zum Zurücksetzen.';

  @override
  String get forgotPasswordIdentifier => 'Benutzername oder E-Mail';

  @override
  String get forgotPasswordIdentifierRequired =>
      'Gib deinen Benutzernamen oder deine E-Mail-Adresse ein.';

  @override
  String get forgotPasswordSubmit => 'Link senden';

  @override
  String get forgotPasswordSent =>
      'Falls ein passendes Konto existiert, wurde ein Link zum Zurücksetzen gesendet.';

  @override
  String get forgotPasswordBackToLogin => 'Zurück zur Anmeldung';

  @override
  String get resetPasswordTitle => 'Neues Passwort festlegen';

  @override
  String get resetPasswordNew => 'Neues Passwort';

  @override
  String get resetPasswordConfirm => 'Passwort bestätigen';

  @override
  String get resetPasswordSubmit => 'Passwort speichern';

  @override
  String get resetPasswordSuccess =>
      'Dein Passwort wurde geändert. Du kannst dich jetzt anmelden.';

  @override
  String get resetPasswordMismatch => 'Die Passwörter stimmen nicht überein.';

  @override
  String get resetPasswordTooShort =>
      'Das Passwort muss mindestens 8 Zeichen lang sein.';

  @override
  String get resetPasswordInvalid =>
      'Dieser Link zum Zurücksetzen ist ungültig oder abgelaufen - fordere einen neuen an.';

  @override
  String get resetPasswordMissing =>
      'Dieser Link zum Zurücksetzen ist unvollständig - fordere einen neuen an.';

  @override
  String get resetPasswordMinLength => 'Mindestens 8 Zeichen.';

  @override
  String get resetPasswordLink => 'Link aus der E-Mail';

  @override
  String get resetPasswordLinkHint =>
      'Öffne den Link aus der E-Mail im Browser oder füge ihn hier ein.';

  @override
  String get calendarViewWeek => 'Woche';

  @override
  String get calendarViewDay => 'Tag';

  @override
  String get calendarAllDayShort => 'ganztägig';

  @override
  String calendarMoreEvents(int count) {
    return '+$count weitere';
  }

  @override
  String get taskViewLabel => 'Ansicht';

  @override
  String get taskViewKanban => 'Kanban';

  @override
  String get taskKanbanOpen => 'Offen';

  @override
  String get taskKanbanInProgress => 'In Bearbeitung';

  @override
  String get taskKanbanDone => 'Erledigt';

  @override
  String get taskKanbanArchiveDone => 'Alles Erledigte archivieren';

  @override
  String get taskKanbanArchiveDoneConfirm =>
      'Alle erledigten Aufgaben in dieser Spalte archivieren?';

  @override
  String get taskKanbanArchiveDoneAction => 'Archivieren';

  @override
  String get taskKanbanStart => 'Starten';

  @override
  String get taskKanbanFinish => 'Erledigen';

  @override
  String taskKanbanToDoneNamed(String title) {
    return '$title als erledigt markieren';
  }

  @override
  String taskKanbanToInProgressNamed(String title) {
    return '$title in Bearbeitung setzen';
  }

  @override
  String taskKanbanToOpenNamed(String title) {
    return '$title erneut öffnen';
  }

  @override
  String get taskViewListDue => 'Liste nach Fälligkeit';

  @override
  String get taskViewListCategory => 'Liste nach Kategorie';

  @override
  String get budgetSubscriptionYearlyProjection => 'Jahresprognose';

  @override
  String get budgetSubscriptionRenewalForecast => 'Verlängerungsprognose';

  @override
  String budgetSubscriptionForecastPeak(String month) {
    return 'Höchster Monat: $month';
  }

  @override
  String get budgetSubscriptionByCategory => 'Nach Kategorie';

  @override
  String get budgetSubscriptionByPaymentMethod => 'Nach Zahlungsart';

  @override
  String get budgetSubscriptionNoAnalytics => 'Noch keine Ausgabendaten.';

  @override
  String get budgetSubscriptionSort => 'Sortierung';

  @override
  String get budgetSubscriptionSortDue => 'Nächstes Fälligkeitsdatum';

  @override
  String get budgetSubscriptionSortCostDesc => 'Höchste monatliche Kosten';

  @override
  String get budgetSubscriptionSortCostAsc => 'Niedrigste monatliche Kosten';

  @override
  String get budgetSubscriptionSortName => 'Alphabetisch';

  @override
  String get budgetSubscriptionFilters => 'Filter';

  @override
  String budgetSubscriptionFiltersActive(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Filter ($count aktiv)',
      one: 'Filter ($count aktiv)',
    );
    return '$_temp0';
  }

  @override
  String get budgetSubscriptionFilterReset => 'Filter zurücksetzen';

  @override
  String get budgetSubscriptionOverBudgetAction => 'Teuerste zuerst';

  @override
  String get budgetSubscriptionRefreshRates => 'Kurse aktualisieren';

  @override
  String budgetSubscriptionBudgetUsed(String percent) {
    return '$percent des Budgets genutzt';
  }

  @override
  String budgetSubscriptionFilterChip(String field, String value) {
    return '$field: $value';
  }

  @override
  String budgetSubscriptionRemoveFilter(String name) {
    return 'Filter $name entfernen';
  }

  @override
  String get todayFamily => 'Familie';

  @override
  String get todayFamilyEveryone => 'Alle';

  @override
  String get todayFamilyOnlyShared => 'Nur gemeinsame Termine';

  @override
  String get todayFamilyDoneToday => 'Für heute durch';

  @override
  String get todayFamilyFree => 'Heute frei';

  @override
  String todayFamilyOpenTasks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Aufgaben',
      one: '$count Aufgabe',
    );
    return '$_temp0';
  }

  @override
  String todayFamilyTally(String open, String done) {
    return 'Aufgaben heute: $open offen, $done erledigt';
  }

  @override
  String get todayFamilyCalm => 'Heute sind keine Aufgaben verteilt';

  @override
  String todayFamilyAnd(String names, String last) {
    return '$names und $last';
  }

  @override
  String get scheduleComparePeople => 'Personen vergleichen';

  @override
  String scheduleComparePeopleCount(int count) {
    return 'Personen vergleichen ($count)';
  }

  @override
  String get scheduleCompareEmptyTitle => 'Personen zum Vergleichen auswählen';

  @override
  String get scheduleCompareEmptyBody =>
      'Wähle oben mindestens ein Haushaltsmitglied aus, um die Wochenpläne nebeneinander zu sehen.';

  @override
  String scheduleContinuesUntil(String time) {
    return '…geht bis $time';
  }

  @override
  String get scheduleFreeDay => 'Freier Tag';

  @override
  String get scheduleEntryDetailTitle => 'Schichtdetails';

  @override
  String get calendarPrevWeek => 'Vorherige Woche';

  @override
  String get calendarNextWeek => 'Nächste Woche';

  @override
  String get calendarPrevDay => 'Vorheriger Tag';

  @override
  String get calendarNextDay => 'Nächster Tag';

  @override
  String calendarMonthOpenDay(String date) {
    return 'Tagesansicht für $date öffnen';
  }

  @override
  String scheduleCompareRange(String from, String to) {
    return '$from – $to';
  }

  @override
  String get inventoryMetricItems => 'Gegenstände';

  @override
  String get inventoryMetricValue => 'Gesamtwert';

  @override
  String get splitSearchGroups => 'Gruppen durchsuchen';

  @override
  String get splitAllCategories => 'Alle Kategorien';

  @override
  String get splitCategoryLabel => 'Kategorie';

  @override
  String get splitCategoryFilter => 'Ausgaben nach Kategorie filtern';

  @override
  String get splitNoExpensesInCategory => 'Keine Ausgaben in dieser Kategorie.';

  @override
  String get splitNothingFound => 'Nichts gefunden';

  @override
  String get shoppingImportMeals => 'Aus dem Essensplan';

  @override
  String get shoppingImportMealsTitle => 'Aus dem Essensplan übernehmen';

  @override
  String get shoppingImportMealsAction => 'Übernehmen';

  @override
  String shoppingImportMealsPreview(int count, String mealsText) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Zutaten aus $mealsText werden übernommen.',
      one: '$count Zutat aus $mealsText wird übernommen.',
    );
    return '$_temp0';
  }

  @override
  String shoppingImportMealsPreviewMeals(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Mahlzeiten',
      one: '$count Mahlzeit',
    );
    return '$_temp0';
  }

  @override
  String shoppingImportMealsPreviewSkipped(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stehen schon auf der Liste.',
      one: '$count steht schon auf der Liste.',
    );
    return '$_temp0';
  }

  @override
  String get shoppingImportMealsEmpty =>
      'Im gewählten Zeitraum wurden keine Essensplan-Zutaten gefunden.';

  @override
  String get shoppingImportFrom => 'Von';

  @override
  String get shoppingImportTo => 'Bis';

  @override
  String kitchenTransferTooLarge(String limit) {
    return 'Das sind zu viele Zutaten auf einmal. Höchstens $limit lassen sich zusammen übernehmen und wieder rückgängig machen.';
  }

  @override
  String get pairDisplayTitle => 'Tablet koppeln';

  @override
  String get pairDisplayIntro =>
      'Gib den Kopplungscode ein, den die Einstellungen anzeigen.';

  @override
  String get pairDisplayCodeLabel => 'Kopplungscode';

  @override
  String get pairDisplayCodeHint =>
      'Zehn Zeichen, Groß- und Kleinschreibung egal.';

  @override
  String get pairDisplayLabelLabel => 'Name dieses Geräts';

  @override
  String get pairDisplayLabelHint =>
      'Hilft später zu erkennen, welches Gerät gemeint ist.';

  @override
  String get pairDisplaySubmit => 'Koppeln';

  @override
  String get pairDisplayFailed => 'Dieser Kopplungscode gilt nicht.';

  @override
  String get pairDisplayCodeRequired =>
      'Gib den Kopplungscode aus den Einstellungen ein.';

  @override
  String get pairDisplayCodeLength =>
      'Der Kopplungscode hat zehn Zeichen. Prüfe, ob eins fehlt oder zu viel ist.';

  @override
  String get pairDisplayOpen => 'Als Wandanzeige koppeln';

  @override
  String get pairDisplayEnded =>
      'Dieses Tablet ist nicht mehr gekoppelt. Hol in der Verwaltung einen neuen Kopplungscode.';

  @override
  String get pairDisplayUnpair => 'Kopplung aufheben';

  @override
  String get pairDisplayUnpairTitle => 'Kopplung aufheben?';

  @override
  String get pairDisplayUnpairBody =>
      'Das Tablet vergisst die Kopplung und die Daten auf diesem Gerät. In der Verwaltung steht es weiter, bis ein Admin es entfernt.';

  @override
  String pairDisplayAbout(String name) {
    return 'Wandanzeige „$name“';
  }

  @override
  String get rewardRequestAction => 'Anfrage senden';

  @override
  String get rewardToastRequested => 'Anfrage gesendet';

  @override
  String get wallEnter => 'Wand-Modus starten';

  @override
  String get wallExit => 'Wand-Modus beenden';

  @override
  String wallEntered(String action) {
    return 'Wand-Modus: ein festes Programm für die Wand, unabhängig von deiner Übersicht. Hinaus geht es über »$action« unten oder mit Zurück.';
  }

  @override
  String wallExited(String action) {
    return 'Wand-Modus beendet. Über »$action« im Seitenkopf geht es zurück.';
  }

  @override
  String get wallWho => 'Wer heute dran ist';

  @override
  String wallWhoCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Einträge heute',
      one: '1 Eintrag heute',
    );
    return '$_temp0';
  }

  @override
  String wallWhoDoneMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '+$count erledigt',
      one: '+$count erledigt',
    );
    return '$_temp0';
  }

  @override
  String wallMorePeople(int count) {
    return '+$count weitere';
  }

  @override
  String get wallTodayTitle => 'Heute wichtig';

  @override
  String wallTodayMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '+$count weitere heute',
      one: '+$count weiterer heute',
    );
    return '$_temp0';
  }

  @override
  String wallUpdatedAt(String time) {
    return 'Stand $time';
  }

  @override
  String get wallAllDone => 'Alles für heute erledigt';

  @override
  String get wallFree => 'Heute frei';

  @override
  String get wallNothingElse => 'Danach steht heute nichts mehr an';

  @override
  String wallNothingElseTomorrow(String title) {
    return 'Danach steht heute nichts mehr an - morgen: $title';
  }

  @override
  String wallShoppingCount(int count) {
    return '$count offen';
  }

  @override
  String get wallShopping => 'Einkauf';

  @override
  String get wallRunning => 'läuft gerade';

  @override
  String get wallModeLabel => 'Wand-Modus';

  @override
  String get wallModeHint =>
      'Zeigt die Startseite auf diesem Gerät als ruhige Anzeige fürs Wandtablet: Uhrzeit, Tagesprogramm, wer heute dran ist und das Wetter - groß genug für zwei Meter Abstand, ohne Bedienung. In den Nachtstunden dunkelt sie ab. Gilt nur hier, nicht für die anderen Geräte im Haushalt.';

  @override
  String wallModeOn(String page) {
    return 'Wand-Modus an - sichtbar unter $page.';
  }

  @override
  String get wallModeOff => 'Wand-Modus aus.';

  @override
  String get wallNightHours => 'Nachtstunden';

  @override
  String get wallNightHoursHint =>
      'In diesen Stunden dunkeln Wand-Modus und Bildschirmschoner ab, nach der Uhr des Haushalts. Gilt nur für dieses Gerät.';

  @override
  String get wallNightFrom => 'Abdunkeln ab';

  @override
  String get wallNightUntil => 'Abdunkeln bis';

  @override
  String get wallOverdue => 'überfällig';

  @override
  String get wallPickup => 'Abholung';

  @override
  String get wallWhoNone => 'Heute ist niemand eingeteilt';

  @override
  String get wallTimerLabel => 'Küchentimer';

  @override
  String wallTimerMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Min',
      one: '$count Min',
    );
    return '$_temp0';
  }

  @override
  String get wallTimerCancel => 'Timer abbrechen';

  @override
  String get wallTimerAcknowledge => 'Timer aus';

  @override
  String get wallTimerDone => 'Fertig';

  @override
  String wallTimerStarted(String duration) {
    return 'Küchentimer läuft: $duration';
  }

  @override
  String get wallTimerCancelled => 'Küchentimer abgebrochen';

  @override
  String get screensaverOffTitle => 'Foto-Bildschirmschoner';

  @override
  String get screensaverNeedsImmich =>
      'Der Bildschirmschoner startet, sobald ein Admin Immich verbunden hat. Danach stellst du hier Wartezeit, Uhrzeit und Bildausschnitt für dieses Gerät ein.';

  @override
  String get screensaverConnectImmich => 'Immich verbinden';

  @override
  String get screensaverIdleLabel => 'Bildschirmschoner starten nach';

  @override
  String get screensaverIdleHint =>
      'So lange bleibt dieses Gerät unberührt, bevor der Foto-Bildschirmschoner startet. Gilt nur hier, nicht für die anderen Geräte im Haushalt. Wirkt erst, wenn ein Admin Immich verbunden hat.';

  @override
  String screensaverIdleSaved(String delay) {
    return 'Wartezeit des Bildschirmschoners auf diesem Gerät: $delay.';
  }

  @override
  String get screensaverClockLabel => 'Uhrzeit im Bildschirmschoner anzeigen';

  @override
  String get screensaverClockHint =>
      'Die aktuelle Uhrzeit, in der Ecke gegenüber der Fotobeschriftung. Gilt nur für dieses Gerät.';

  @override
  String get screensaverCoverLabel => 'Foto füllt den Bildschirm';

  @override
  String get screensaverCoverHint =>
      'Fotos füllen den ganzen Bildschirm, statt hineinzupassen. Die Ränder werden abgeschnitten, vor allem bei Fotos im Hochformat. Gilt nur für dieses Gerät.';

  @override
  String get screensaverDeviceSaved =>
      'Für dieses Gerät gespeichert. Gilt ab dem nächsten Start des Bildschirmschoners.';

  @override
  String get wallScreensaverStart => 'Bildschirmschoner';

  @override
  String get wallScreensaverNone => 'Bildschirmschoner nicht verfügbar.';

  @override
  String screensaverMinutes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Minuten',
      one: '1 Minute',
    );
    return '$_temp0';
  }

  @override
  String calendarTaskEntry(String title) {
    return 'Aufgabe: $title';
  }

  @override
  String get calendarTaskKind => 'Aufgabe';

  @override
  String calendarDayTasks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Aufgaben fällig',
      one: '1 Aufgabe fällig',
    );
    return '$_temp0';
  }

  @override
  String get taskStartDateLabel => 'Startdatum';

  @override
  String taskStartsOn(String date) {
    return 'Startet am $date';
  }

  @override
  String get taskShowPlanned => 'Geplante anzeigen';

  @override
  String get subtaskRenameTitle => 'Teilaufgabe';

  @override
  String taskDoneSubtasksOpen(int count, String title) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '„$title“ erledigt - $count Teilaufgaben noch offen.',
      one: '„$title“ erledigt - eine Teilaufgabe noch offen.',
    );
    return '$_temp0';
  }

  @override
  String get taskCheckAllSubtasks => 'Alle abhaken';

  @override
  String taskSubtasksAllDone(String title) {
    return '„$title“ und alle Teilaufgaben erledigt.';
  }

  @override
  String get eventWholeSeriesOnly =>
      'Du kannst nur die ganze Serie ändern. Speichern oder Löschen betrifft alle Termine.';

  @override
  String get eventWholeSeriesEditTitle => 'Ganze Serie bearbeiten?';

  @override
  String eventWholeSeriesEditDetail(String title) {
    return 'Wenn du „$title“ speicherst, werden alle Termine der Serie geändert.';
  }

  @override
  String get eventWholeSeriesEditConfirm => 'Serie speichern';

  @override
  String get eventWholeSeriesDeleteTitle => 'Ganze Serie löschen?';

  @override
  String eventWholeSeriesDeleteDetail(String title) {
    return 'Wenn du „$title“ löschst, werden alle Termine der Serie unwiderruflich gelöscht.';
  }

  @override
  String get eventWholeSeriesDeleteConfirm => 'Serie löschen';

  @override
  String get eventConnectedSeriesDeleteTitle => 'Ganze Serie löschen?';

  @override
  String eventConnectedSeriesDeleteDetail(String title) {
    return '„$title“ stammt aus einem synchronisierten Kalender. Einzelne Vorkommen lassen sich dort nicht ausnehmen - gelöscht wird die ganze Serie, mit allen Vorkommen.';
  }

  @override
  String get eventConnectedSeriesDeleteConfirm => 'Serie löschen';

  @override
  String get eventSubscribedSeriesDeleteTitle => 'Abo-Serie löschen?';

  @override
  String eventSubscribedSeriesDeleteDetail(String title) {
    return '„$title“ stammt aus einem abonnierten Kalender. Yuvomi kann dort nichts löschen - die Serie verschwindet nur bis zum nächsten Abgleich; dauerhaft wird sie erst, wenn du das Abo abbestellst.';
  }

  @override
  String get eventSubscribedSeriesDeleteConfirm => 'Trotzdem löschen';

  @override
  String get calendarFiltersSources => 'Kalender';

  @override
  String get calendarScheduleBlocks => 'Schichten als Zeitblöcke anzeigen';

  @override
  String get calendarScheduleBlocksHint =>
      'Aus: Schichten erscheinen in der Wochen- und Tagesansicht als kompakte ganztägige Chips.';

  @override
  String get calendarFiltersDisplay => 'Darstellung';

  @override
  String get calendarShiftLegend => 'Legende der Schichten';

  @override
  String calendarWeekNumber(String week, String month, String year) {
    return 'KW $week · $month $year';
  }

  @override
  String get calendarMonthTitles => 'Termintitel';

  @override
  String get budgetSmoothed =>
      'Virtuelles Budget (gleichmäßig auf Monate verteilen)';

  @override
  String get budgetSmoothedHint =>
      'Verteilt den Betrag gleichmäßig über die Monate - z. B. 1.200 €/Jahr werden als 100 €/Monat angezeigt.';

  @override
  String get budgetSmoothedBadge => 'virtuell';

  @override
  String get budgetSmoothedShort => 'Virtuelles Budget';

  @override
  String budgetSmoothedAmount(String amount) {
    return '$amount je Periode, auf die Monate verteilt';
  }

  @override
  String get budgetLoanPaymentTypeLocked =>
      'Einnahme oder Ausgabe folgt der Art des Darlehens und wird dort geändert.';

  @override
  String get budgetAmountExceedsLoan =>
      'Der Betrag ist höher als der offene Rest des Darlehens';

  @override
  String get budgetAccountColor => 'Farbe';

  @override
  String get budgetAccountColorDefault => 'Standardfarbe';

  @override
  String get budgetColorTeal => 'Türkis';

  @override
  String get budgetColorBlue => 'Blau';

  @override
  String get budgetColorViolet => 'Violett';

  @override
  String get budgetColorMagenta => 'Magenta';

  @override
  String get budgetColorOrange => 'Orange';

  @override
  String get budgetColorGreen => 'Grün';

  @override
  String get budgetColorOcher => 'Ocker';

  @override
  String splitExactSharesConverted(String currency, String amount) {
    return 'Exakte Anteile in $currency, umgerechnet aus $amount.';
  }

  @override
  String splitConversionKept(String amount) {
    return 'Umgerechnet in $amount. Ein anderer Betrag oder eine andere Währung beendet die Umrechnung.';
  }

  @override
  String splitConversionEnded(String currency) {
    return 'Die Umrechnung entfällt: Die Anteile zählen jetzt in $currency.';
  }

  @override
  String get shiftPresetEarly => 'Frühschicht';

  @override
  String get shiftPresetLate => 'Spätschicht';

  @override
  String get shiftPresetNight => 'Nachtschicht';

  @override
  String get shiftPresetDay => 'Tagschicht';

  @override
  String get shiftPresetFullDay => '24-Stunden-Schicht';

  @override
  String get shiftPresetVacation => 'Urlaub';

  @override
  String get shiftPresetSick => 'Krank';

  @override
  String get shiftPresetPeriod1 => '1. Stunde';

  @override
  String get shiftPresetPeriod2 => '2. Stunde';

  @override
  String get shiftPresetPeriod3 => '3. Stunde';

  @override
  String get shiftPresetPeriod4 => '4. Stunde';

  @override
  String get shiftPresetExam => 'Prüfung';

  @override
  String get shiftPresetLecture => 'Vorlesung';

  @override
  String get shiftPresetSeminar => 'Seminar';

  @override
  String get shiftPresetLab => 'Praktikum';

  @override
  String get shiftPresetCodeEarly => 'F';

  @override
  String get shiftPresetCodeLate => 'S';

  @override
  String get shiftPresetCodeNight => 'N';

  @override
  String get shiftPresetCodeDay => 'T';

  @override
  String get shiftPresetCodeVacation => 'U';

  @override
  String get shiftPresetCodeSick => 'K';

  @override
  String get shiftPresetCodeExam => 'PR';

  @override
  String get shiftPresetCodeLecture => 'VL';

  @override
  String get shiftPresetCodeSeminar => 'SE';

  @override
  String get shiftPresetCodeLab => 'PK';

  @override
  String get scheduleQuickStart => 'Typische Schichtarten anlegen:';

  @override
  String scheduleQuickStartCreated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Schichtarten angelegt.',
      one: 'Eine Schichtart angelegt.',
    );
    return '$_temp0';
  }

  @override
  String get scheduleQuickStartNothingNew =>
      'Bereits eingerichtet - nichts Neues anzulegen.';

  @override
  String get schedulePreset => 'Vorlage';

  @override
  String get schedulePresetCustom => 'Eigene Eingabe';

  @override
  String get schedulePresetShared => 'Allgemein';

  @override
  String get scheduleTypesEmptyTitle => 'Noch keine Schichtarten';

  @override
  String get scheduleTypesEmptyDescription =>
      'Lege ein paar gängige Schichtarten an, um loszulegen, oder erstelle eigene.';

  @override
  String get healthVitalUnusualHigh =>
      'Ungewöhnlich hoch. Bitte prüfe den Wert, speichern kannst du ihn trotzdem.';

  @override
  String get healthVitalUnusualLow =>
      'Ungewöhnlich niedrig. Bitte prüfe den Wert, speichern kannst du ihn trotzdem.';

  @override
  String get healthTabOverview => 'Übersicht';

  @override
  String get healthOverviewAreas => 'Alle Bereiche';

  @override
  String get healthOverviewDueToday => 'Heute fällig';

  @override
  String get healthOverviewQuick => 'Schnell erfassen';

  @override
  String get healthOverviewQuickMeds => 'Einnahme';

  @override
  String get healthOverviewQuickVital => 'Messwert';

  @override
  String get healthOverviewQuickActivity => 'Training';

  @override
  String healthOverviewCycleDay(int day, String phase) {
    return 'Zyklustag $day · $phase';
  }

  @override
  String healthStreakDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Tage in Folge',
      one: '1 Tag in Folge',
    );
    return '$_temp0';
  }

  @override
  String get documentsViewGrid => 'Rasteransicht';

  @override
  String get documentsViewList => 'Listenansicht';

  @override
  String get documentShare => 'Teilen';

  @override
  String get documentPreviewEnlarge => 'Vorschau vergrößern';

  @override
  String get documentPdfPageError => 'Seite konnte nicht angezeigt werden.';

  @override
  String documentPdfPageLabel(int n, int total) {
    return 'Seite $n von $total';
  }

  @override
  String get documentPreviewLoad => 'Vorschau laden';

  @override
  String get documentPreviewFailed => 'Die Vorschau ließ sich nicht anzeigen.';

  @override
  String get documentPreviewTextCut => 'Die Vorschau zeigt nur den Anfang.';

  @override
  String get documentShareFailed => 'Die Datei ließ sich nicht weitergeben.';

  @override
  String get documentShareNoApp =>
      'Auf diesem Gerät nimmt keine App die Datei an.';

  @override
  String get documentDmsOpen => 'Im DMS öffnen';

  @override
  String get contactNickname => 'Spitzname';

  @override
  String get appNameTitle => 'App-Name';

  @override
  String get appNameLabel => 'Anwendungsname';

  @override
  String get appNameSaved => 'Anwendungsname gespeichert.';

  @override
  String get appNameReset => 'Auf Original zurücksetzen';

  @override
  String get appNameHint =>
      'So heißt eure Instanz in der Web-App (Seitenleiste, Browser-Titel, Anmeldung) und in Einladungen. Ein leeres Feld stellt den ursprünglichen Namen wieder her.';

  @override
  String get regionLabel => 'Region';

  @override
  String get regionCustom => 'Benutzerdefiniert';

  @override
  String get regionSaved => 'Region gespeichert.';

  @override
  String get regionHint =>
      'Setzt Währung, Zahlen-, Datums- und Zeitformat passend zur Region (z. B. Schweiz: 1\'234.50). Einzeln stellst du die Währung hier und Datum und Uhrzeit in „Eigene Einstellungen“ ein.';

  @override
  String regionHintNamed(String name, String hint) {
    return 'Zurzeit: $name. $hint';
  }

  @override
  String get weatherLocateBtn => 'Standort ermitteln';

  @override
  String get weatherLocateSuccess => 'Standort erfolgreich ermittelt.';

  @override
  String get weatherLocateDenied =>
      'Der Zugriff auf den Standort ist nicht erlaubt. Gib ihn in den Einstellungen des Geräts frei oder suche den Ort.';

  @override
  String get weatherLocateOff =>
      'Der Standort ist auf dem Gerät ausgeschaltet. Schalte ihn ein oder suche den Ort.';

  @override
  String get weatherLocateFailed =>
      'Der Standort ließ sich nicht ermitteln. Suche den Ort.';

  @override
  String get ownWeatherFollowHint =>
      'Solange die App vorn oder die Übersicht der Web-App offen ist, folgt dein Standort dem Gerät.';

  @override
  String get ownWeatherFollowBlocked =>
      'Geht nur mit Open-Meteo als Wetterdienst des Haushalts oder mit einem eigenen Standort.';

  @override
  String get membersLastSsoAdmin =>
      'Das ist der letzte Administrator mit SSO-Verknüpfung. Verknüpfe zuerst einen weiteren Administrator.';

  @override
  String get membersGiveUpTitle => 'Eigene Admin-Rolle abgeben?';

  @override
  String get membersGiveUpDetail =>
      'Danach richtest du den Haushalt nicht mehr ein: Mitglieder, Rechte und die Einstellungen des Haushalts sind dir verschlossen. Die Verwaltung bleibt für dein eigenes Konto offen. Zurückgeben kann dir die Rolle nur ein anderer Admin.';

  @override
  String get membersGiveUp => 'Rolle abgeben';

  @override
  String get membersGivenUp => 'Du bist kein Admin mehr.';

  @override
  String get immichPreview => 'Vorschau';

  @override
  String get immichPreviewUnavailable =>
      'Ein Foto aus Immich konnte nicht geladen werden.';

  @override
  String get pantryUnitTubeOne => 'Tube';

  @override
  String get pantryUnitTubeOther => 'Tuben';

  @override
  String get pantryUnitRollOne => 'Rolle';

  @override
  String get pantryUnitRollOther => 'Rollen';

  @override
  String get pantryUnitBoxOne => 'Karton';

  @override
  String get pantryUnitBoxOther => 'Kartons';

  @override
  String get pantryUnitPortionOne => 'Portion';

  @override
  String get pantryUnitPortionOther => 'Portionen';

  @override
  String get pantryFailUnitUnknown =>
      'Der Server kennt diese Einheit noch nicht. Wähle eine andere, oder aktualisiere Yuvomi auf dem Server.';

  @override
  String get recipeLinkHintHousehold =>
      'Wähle aus deinem Vorrat, was diese Zutat meint. Yuvomi rät nichts - es gilt nur, was du hier bestätigst. Die Verknüpfung gilt für jedes Rezept, das diese Zutat genauso nennt.';

  @override
  String get recipeLinkBulkHintHousehold =>
      'Wähle für jede Zutat aus deinem Vorrat, was sie meint. Yuvomi rät nichts - es gilt nur, was du hier bestätigst. Die Verknüpfung gilt für jedes Rezept, das diese Zutat genauso nennt.';

  @override
  String get recipeFailPantryProductGone =>
      'Das gewählte Produkt im Vorrat gibt es nicht mehr.';

  @override
  String pantryProductDeletedWithLinks(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Produkt $name gelöscht, samt seinen $count Verknüpfungen in Rezepten.',
      one: 'Produkt $name gelöscht, samt seiner Verknüpfung in Rezepten.',
    );
    return '$_temp0';
  }

  @override
  String get uploadFailTooLargeInBetween =>
      'Die Datei ist zu groß für den Server. Läuft Yuvomi hinter einem Reverse Proxy, muss dessen Upload-Grenze mindestens so hoch sein wie die von Yuvomi.';

  @override
  String get uploadFailStorageChanged =>
      'Der Speicherort der Dokumente wurde gerade geändert. Bitte noch einmal hochladen.';

  @override
  String get passwordPasskeysWarning =>
      'Wenn du dein Passwort änderst, werden alle deine Passkeys entfernt. Richte sie danach erneut ein.';

  @override
  String membersSignOutPasskeys(String name) {
    return 'Auch die Passkeys von $name werden entfernt und müssen danach neu eingerichtet werden.';
  }

  @override
  String get membersNewPasswordPasskeysHint =>
      'Leer lassen, damit das Passwort bleibt. Ein neues Passwort entfernt die Passkeys des Mitglieds.';

  @override
  String get reminderBell => 'Erinnerung';

  @override
  String get availabilityTitle => 'Verfügbarkeit';

  @override
  String get availabilityStateAvailable => 'Verfügbar';

  @override
  String get availabilityStateBusy => 'Beschäftigt';

  @override
  String get availabilityStateDoNotDisturb => 'Nicht stören';

  @override
  String get availabilityStateAway => 'Abwesend';

  @override
  String get availabilityNoteLabel => 'Notiz (optional)';

  @override
  String get availabilityClear => 'Status löschen';

  @override
  String get availabilityExpiresLabel => 'Läuft ab';

  @override
  String get availabilityDurationHour => '1 Stunde';

  @override
  String get availabilityDurationFourHours => '4 Stunden';

  @override
  String get availabilityDurationEndOfDay => 'Bis Mitternacht';

  @override
  String get availabilityDurationTomorrow => 'Bis morgen 8 Uhr';

  @override
  String get availabilityDurationWeek => '1 Woche';

  @override
  String get availabilityNone => 'Kein Status gesetzt';

  @override
  String get availabilityFailPast =>
      'Dieser Zeitpunkt ist schon vorbei. Bitte eine andere Dauer wählen.';

  @override
  String get availabilityFailUnsupported =>
      'Dieser Server kennt die Verfügbarkeit nicht.';

  @override
  String get taskDueClearReminderHint =>
      'Die Erinnerung wird beim Speichern mit entfernt.';

  @override
  String taskDueOthersRemoved(String title) {
    return '„$title“: Mit der Fälligkeit sind auch die Erinnerungen anderer Mitglieder entfernt.';
  }

  @override
  String taskDueOthersRemovedMany(int count) {
    return '$count Aufgaben: Mit der Fälligkeit sind auch die Erinnerungen anderer Mitglieder entfernt.';
  }

  @override
  String get contactBirthdayLinkedHint =>
      'Kommt aus dem Modul Geburtstage und wird dort geändert.';

  @override
  String get ssoHintHomeAssistant =>
      'Dieser Server nutzt die Anmeldung mit Home Assistant. Melde dich im Browser mit Home Assistant an und erzeuge dort einen Kopplungscode.';

  @override
  String get ssoBesidePassword =>
      'Meldest du dich im Browser mit Single Sign-on an? Dann nimm den Kopplungscode.';

  @override
  String get ssoBesidePasswordHomeAssistant =>
      'Meldest du dich im Browser mit Home Assistant an? Dann nimm den Kopplungscode.';

  @override
  String get budgetConfirmSingleHint =>
      'Diese Buchung steht als erwartet da und zählt erst, wenn du sie buchst.';

  @override
  String get budgetWaitsUnknown =>
      'Dieser Server bucht einzelne Buchungen sofort: Die Buchung ist gebucht. „Erst nach Bestätigung“ kennt er nur für Serien.';

  @override
  String get membersHaUser => 'Home-Assistant-Benutzer-ID';

  @override
  String get membersHaUserHint =>
      'Bindet dieses Konto an einen Home-Assistant-Benutzer, damit die Anmeldung mit Home Assistant es findet. Die ID steht in Home Assistant unter Einstellungen > Personen > Benutzer (erweiterter Modus). Leer lassen, um die Bindung zu entfernen.';

  @override
  String get membersHaUserInvalid =>
      'Eine Home-Assistant-Benutzer-ID hat genau 32 Zeichen: Ziffern und die Buchstaben a bis f.';

  @override
  String get membersHaUserTaken =>
      'Dieser Home-Assistant-Benutzer ist bereits mit einem anderen Mitglied verknüpft.';

  @override
  String get membersHaUserNoPassword =>
      'Dieses Konto hat kein Passwort, deshalb kann sein Home-Assistant-Benutzer nicht entfernt werden. Lege zuerst ein Passwort fest.';

  @override
  String membersHaUserSignsOut(String name) {
    return 'Änderst oder entfernst du die ID, meldet der Server $name auf allen Geräten und in allen Browsern ab.';
  }

  @override
  String get membersHaUserSignsOutOwn =>
      'Änderst oder entfernst du die ID, meldet der Server dich auf deinen anderen Geräten und in allen Browsern ab. Diese App meldet sich gleich neu an.';

  @override
  String get membersDeviceLeftTitle => 'Gespeichert';

  @override
  String get membersDeviceLeftText =>
      'Dabei hat der Server dieses Gerät abgemeldet, und es konnte sich nicht neu anmelden. Melde dich neu an; die Daten auf dem Gerät bleiben.';

  @override
  String get taskSubtasksShow => 'Unteraufgaben zeigen';

  @override
  String get taskSubtasksHide => 'Unteraufgaben ausblenden';

  @override
  String get membersSsoOnly => 'Nur SSO-Anmeldung';

  @override
  String get membersSsoOnlyHint =>
      'Das Konto bekommt kein Passwort. Anmelden kann sich das Mitglied nur über SSO.';

  @override
  String get membersSsoOnlyEditHint =>
      'Ist der Schalter an, verliert das Konto sein Passwort und kommt nur noch über SSO herein; der Server meldet es dabei überall ab. Zum Ausschalten setzt du ein neues Passwort.';

  @override
  String get membersSsoOnlyNeedsPassword =>
      'Setze ein neues Passwort, damit das Konto sich wieder damit anmelden kann.';

  @override
  String get membersSsoEmailRequired =>
      'Ein Konto nur mit SSO braucht eine E-Mail-Adresse, damit die erste SSO-Anmeldung es findet.';

  @override
  String get membersSsoEmailAmbiguous =>
      'Diese E-Mail-Adresse hat schon ein anderes Mitglied. SSO könnte die Konten nicht auseinanderhalten.';

  @override
  String get membersSsoOwnTitle => 'Eigenes Passwort entfernen?';

  @override
  String get membersSsoOwnDetail =>
      'Danach meldest du dich nur noch über SSO an. Die Verwaltung in dieser App öffnet nur ein Passwort: Sobald sie sich hier abmeldet, erreichst du sie nur noch in der Web-App.';

  @override
  String get membersSsoOwnConfirm => 'Passwort entfernen';

  @override
  String get ownCalendarDeleteMove => 'In diesen Kalender verschieben';

  @override
  String get ownCalendarDeleteEvents => 'Auch die Termine löschen';

  @override
  String get ownCalendarDeleteExportNote =>
      'Der Exportlink wird dann nicht mehr funktionieren.';

  @override
  String get ownCalendarDeleteEventsNote =>
      'Termine, die du einzeln nicht löschen dürftest, wandern in den Standardkalender.';

  @override
  String get pantryTakeAmount => 'Menge entnehmen';

  @override
  String pantryTakeTitle(String name) {
    return 'Aus „$name“ entnehmen';
  }

  @override
  String get pantryTakeLabel => 'Entnommene Menge';

  @override
  String pantryTakeInStock(String quantity) {
    return 'Vorrätig: $quantity';
  }

  @override
  String get pantryTakeMoreThanStock =>
      'Mehr als vorrätig: der Bestand geht auf 0.';

  @override
  String get pantryTakeSubmit => 'Entnehmen';

  @override
  String pantryTaken(String quantity, String name) {
    return '$quantity aus „$name“ entnommen.';
  }

  @override
  String pantryTakenAll(String name, String quantity) {
    return '„$name“ ist aufgebraucht: $quantity entnommen.';
  }

  @override
  String pantryTakenNothing(String name) {
    return 'Von „$name“ war nichts mehr da.';
  }

  @override
  String get pantryTakeUndone => 'Wieder in den Vorrat gelegt.';

  @override
  String get recipeTakeFromPantry => 'Aus dem Vorrat nehmen';

  @override
  String recipeTakeDone(String items) {
    return 'Aus dem Vorrat genommen: $items.';
  }

  @override
  String recipeTakeShort(String items) {
    return 'Nicht genug vorrätig, jetzt auf 0: $items.';
  }

  @override
  String recipeTakeSkipped(String items) {
    return 'Nicht abgebucht, Menge oder Einheit passt nicht: $items.';
  }

  @override
  String get recipeTakeNone => 'Nichts aus dem Vorrat genommen.';

  @override
  String get recipeTakeUndone => 'Vorrat wiederhergestellt.';

  @override
  String shoppingEstimatedPrice(String price) {
    return '~ $price';
  }

  @override
  String shoppingEstimatedPriceSpoken(String price) {
    return 'ungefähr $price';
  }

  @override
  String get shoppingSummaryRemaining => 'Noch zu kaufen';

  @override
  String get shoppingSummaryPurchased => 'Im Einkaufswagen';

  @override
  String get shoppingSummaryTotal => 'Summe';

  @override
  String get taskClearDue => 'Fälligkeit entfernen';

  @override
  String get taskDueCleared => 'Fälligkeit entfernt.';

  @override
  String get taskDueAndReminderCleared => 'Fälligkeit und Erinnerung entfernt.';

  @override
  String get taskDueRestored => 'Fälligkeit wieder gesetzt.';

  @override
  String get householdOptionsCreatorLabel =>
      'Ersteller in der Aufgabenliste anzeigen';

  @override
  String get householdOptionsCreatorHint =>
      'Zeigt neben dem Aufgabentitel an, wer die Aufgabe erstellt hat.';

  @override
  String get householdOptionsCreatorSaved =>
      'Anzeigeeinstellung für Ersteller gespeichert.';

  @override
  String get taskCreatedByLabel => 'Erstellt von';

  @override
  String rewardRequestNote(String note) {
    return '„$note“';
  }

  @override
  String pantryExpiringMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '+$count weitere',
      one: '+$count weiterer',
    );
    return '$_temp0';
  }

  @override
  String get paperlessTitle => 'Paperless-Ansichten';

  @override
  String get paperlessEmpty =>
      'Diese Paperless-Ansicht enthält keine Dokumente.';

  @override
  String get paperlessNone =>
      'Für dich ist keine Paperless-Ansicht eingebunden.';

  @override
  String get paperlessStays =>
      'Die Dateien bleiben in Paperless; die App hält keine Kopie und zeigt sie nur mit Verbindung.';

  @override
  String get paperlessOpenExternal => 'In Paperless';

  @override
  String get paperlessMore => 'Weitere Dokumente laden';

  @override
  String paperlessTotal(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Dokumente',
      one: '1 Dokument',
    );
    return '$_temp0';
  }

  @override
  String get paperlessSourceView => 'Gespeicherte Paperless-Ansicht';

  @override
  String get paperlessSourceTags => 'Tag-Filter';

  @override
  String get paperlessErrUnsupported =>
      'Diese Paperless-Ansicht enthält nicht unterstützte oder ungültige Filter. Entferne die Ordnerverbindung und verbinde eine unterstützte Ansicht erneut.';

  @override
  String get paperlessErrUnavailable =>
      'Paperless ist nicht erreichbar oder die Ansicht kann nicht gelesen werden. Prüfe die Verbindung und versuche es erneut.';

  @override
  String get paperlessErrGone =>
      'Dieser Ordner oder dieses Dokument ist für dich nicht mehr verfügbar. Aktualisiere die Ordnerliste.';

  @override
  String get paperlessErrChanged =>
      'Der Ordner wurde während des Ladens geändert. Aktualisiere ihn erneut.';

  @override
  String get paperlessErrShare =>
      'Bestätige die Freigabe aller aktuellen und zukünftigen Dokumente dieser Ansicht für den gewählten Personenkreis.';

  @override
  String get paperlessErrInvalid => 'Prüfe Ordnername, Verbindung und Ansicht.';

  @override
  String get paperlessErrForbidden =>
      'Du hast keine Berechtigung für diese Aktion.';

  @override
  String get paperlessErrPreview =>
      'Für diesen Dateityp gibt es keine Vorschau. Lade das Dokument stattdessen herunter.';

  @override
  String get paperlessErrDmsForbidden =>
      'Dein Paperless-Token darf diese Ansicht oder dieses Dokument nicht öffnen. Prüfe seine Berechtigungen in Paperless.';

  @override
  String get paperlessErrToken =>
      'Für diese Ansichten braucht jede Person einen eigenen Paperless-Token. Hinterlege deinen unter Dokumente › Paperless-Ansichten › Einstellungen.';

  @override
  String get paperlessErrTagsChanged =>
      'Die Tags wurden zwischenzeitlich in Paperless geändert. Bitte vor dem Speichern aktualisieren.';

  @override
  String get paperlessErrTagsRestricted =>
      'In Live-Ordnern dürfen nur zentral freigegebene Tags geändert werden. Behalte alle anderen vorhandenen Zuweisungen bei.';

  @override
  String get paperlessErrTagNames =>
      'Einige Tag-Namen konnten mit dem verwendeten Paperless-Token nicht gelesen werden. Prüfe die Tag-Leserechte und ob die Tags in Paperless noch existieren.';

  @override
  String get paperlessFieldCreated => 'Dokumentdatum';

  @override
  String get paperlessFieldAdded => 'Hinzugefügt';

  @override
  String get paperlessFieldModified => 'Geändert';

  @override
  String get paperlessFieldCorrespondent => 'Korrespondent';

  @override
  String get paperlessFieldDocumentType => 'Dokumenttyp';

  @override
  String get paperlessFieldTags => 'Tags';

  @override
  String get paperlessFieldSerial => 'Archivnummer';

  @override
  String get paperlessFieldFilename => 'Dateiname';

  @override
  String get paperlessRefresh => 'Aktualisieren';

  @override
  String get paperlessTags => 'Tags';

  @override
  String paperlessTagsTitle(String name) {
    return 'Tags: $name';
  }

  @override
  String get paperlessTagsHint =>
      'Änderungen werden direkt in Paperless gespeichert.';

  @override
  String get paperlessTagsSearch => 'Tags durchsuchen';

  @override
  String get paperlessTagsEmpty => 'Keine Tags zugewiesen.';

  @override
  String get paperlessTagsChange => 'Tags ändern';

  @override
  String get paperlessTagsSaved => 'Tags in Paperless gespeichert.';

  @override
  String get paperlessTagsForbidden =>
      'Du hast keine Berechtigung, diese Paperless-Tags zu ändern.';

  @override
  String get paperlessTagsFixed => 'Vom Haushalt nicht zum Ändern freigegeben';

  @override
  String get paperlessTagsUnread => 'Die Tags ließen sich nicht lesen.';

  @override
  String get paperlessNeedsAdmin =>
      'Dafür muss die Verwaltung auf diesem Gerät angemeldet sein (Mehr › Verwaltung).';

  @override
  String get paperlessAdd => 'Paperless-Ansicht einbinden';

  @override
  String get paperlessEdit => 'Paperless-Ordner bearbeiten';

  @override
  String get paperlessName => 'Ordnername';

  @override
  String get paperlessAccount => 'Paperless-Verbindung';

  @override
  String get paperlessSource => 'Ordnerquelle';

  @override
  String get paperlessView => 'Gespeicherte Ansicht';

  @override
  String get paperlessNoViews =>
      'Für diesen Paperless-Benutzer sind keine gespeicherten Ansichten verfügbar.';

  @override
  String get paperlessTagMatch => 'Tags verknüpfen';

  @override
  String get paperlessMatchAll => 'Alle gewählten Tags (UND)';

  @override
  String get paperlessMatchAny => 'Mindestens eines der gewählten Tags (ODER)';

  @override
  String get paperlessTagFilterHint =>
      'Wähle mindestens ein Tag. Passende Dokumente erscheinen automatisch. Der Filter lässt sich später nicht ändern; lege dafür einen neuen Ordner an.';

  @override
  String get paperlessVisibility => 'Wer darf den Ordner sehen?';

  @override
  String get paperlessShareConsent =>
      'Ich erlaube dem gewählten Personenkreis, alle aktuellen und zukünftigen Dokumente dieser Ansicht zu lesen und herunterzuladen.';

  @override
  String get paperlessViewHint =>
      'Änderungen an der gespeicherten Ansicht in Paperless ändern auch diesen Ordner. Die Dateien bleiben in Paperless. Ein leerer Filter umfasst alle für die Verbindung lesbaren Dokumente.';

  @override
  String get paperlessRemove => 'Ordnerverbindung entfernen';

  @override
  String paperlessRemoveConfirm(String name) {
    return 'Verbindung zu „$name“ entfernen? Die Dokumente in Paperless bleiben erhalten.';
  }

  @override
  String get paperlessFolderSaved => 'Paperless-Ordner gespeichert.';

  @override
  String get paperlessFolderRemoved => 'Ordnerverbindung entfernt.';

  @override
  String get paperlessNoAccounts =>
      'Richte zuerst unter Verwaltung › Dokumentenmanagement eine Paperless-Verbindung ein.';

  @override
  String get paperlessSettings => 'Live-Ordner Einstellungen';

  @override
  String get paperlessTokenMode => 'DMS-Anmeldung';

  @override
  String get paperlessTokenModeHint =>
      'Gilt für Listen, Vorschau, Downloads und Tags in Live-Ordnern. Die Yuvomi-Ordnerfreigaben gelten weiterhin.';

  @override
  String get paperlessModeShared =>
      'Zentralen API-Token für alle Benutzer verwenden';

  @override
  String get paperlessModePersonal =>
      'Persönlichen API-Token je Benutzer verwenden';

  @override
  String get paperlessMyToken => 'Mein Paperless-API-Token';

  @override
  String get paperlessSaveToken => 'Meinen Token speichern';

  @override
  String get paperlessDeleteToken => 'Meinen Token entfernen';

  @override
  String get paperlessTokenSet =>
      'Ein persönlicher Token ist gespeichert. Sein Wert wird nicht angezeigt.';

  @override
  String get paperlessTokenMissing =>
      'Es ist kein persönlicher Token gespeichert.';

  @override
  String get paperlessTokenSaved => 'Dein Paperless-Token ist gespeichert.';

  @override
  String get paperlessTokenRemoved => 'Dein Paperless-Token ist entfernt.';

  @override
  String get paperlessTokenInvalid =>
      'Gib einen nicht leeren API-Token mit maximal 500 Zeichen ohne Zeilenumbrüche ein.';

  @override
  String get paperlessTokenSharedNote =>
      'Dieser Haushalt liest Paperless mit einem gemeinsamen Token; ein eigener ist nicht nötig.';

  @override
  String get paperlessAllowedTags => 'Verfügbare Tags für Live-Ordner';

  @override
  String get paperlessAllowedTagsHint =>
      'Wähle die Tags, die in Live-Ordnern vergeben oder entfernt werden dürfen. Andere vorhandene Zuweisungen bleiben erhalten. Einzeln verknüpfte Dokumente behalten ihre bisherige Tag-Auswahl.';

  @override
  String get paperlessAllTags => 'Alle Tags zulassen';

  @override
  String get paperlessSelectedTags => 'Nur ausgewählte Tags zulassen';

  @override
  String get paperlessDisplayFields => 'Anzeigefelder';

  @override
  String get paperlessDisplayFieldsHint =>
      'Wähle die zusätzlichen Angaben für alle Live-Ordner dieser Verbindung. Der Name bleibt immer sichtbar.';

  @override
  String get paperlessSettingsSaved => 'Live-Ordner Einstellungen gespeichert.';

  @override
  String get paperlessSettingsAdmin => 'Einstellungen des Haushalts';

  @override
  String get paperlessSettingsLoad => 'Einstellungen des Haushalts laden';

  @override
  String todayDosesOpen(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Dosen offen',
      one: '$count Dosis offen',
    );
    return '$_temp0';
  }

  @override
  String get todayDose => 'Medikament';

  @override
  String todayNextUp(String event) {
    return 'Als Nächstes: $event';
  }

  @override
  String todayDoseAt(String time) {
    return 'Medikament · $time';
  }

  @override
  String todayDoseOverdue(String time) {
    return 'Medikament · überfällig seit $time';
  }

  @override
  String todayApprovals(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Einlösungen zu bestätigen',
      one: '1 Einlösung zu bestätigen',
    );
    return '$_temp0';
  }

  @override
  String get todayBudgetMonth => 'Budget diesen Monat';

  @override
  String todayBudgetLine(String balance) {
    return 'Saldo $balance';
  }

  @override
  String todayBudgetRate(int percent) {
    return 'Sparquote $percent %';
  }

  @override
  String todayBudgetTop(String title, String amount) {
    return 'Größte Ausgabe: $title ($amount)';
  }

  @override
  String todayShiftOf(String name) {
    return 'Schicht von $name';
  }

  @override
  String get todayAhead => 'Demnächst';

  @override
  String get todayLaterTasks => 'Später fällig';

  @override
  String todayUndatedTasks(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count offene Aufgaben ohne Datum',
      one: '1 offene Aufgabe ohne Datum',
    );
    return '$_temp0';
  }

  @override
  String todayLaterMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'und $count weitere',
      one: 'und 1 weitere',
    );
    return '$_temp0';
  }

  @override
  String navTasksOverdue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Aufgaben überfällig',
      one: '1 Aufgabe überfällig',
    );
    return '$_temp0';
  }

  @override
  String navBirthdaysSoon(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Geburtstage in den nächsten drei Tagen',
      one: '1 Geburtstag in den nächsten drei Tagen',
    );
    return '$_temp0';
  }

  @override
  String navInventoryDue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Fristen laufen ab',
      one: '1 Frist läuft ab',
    );
    return '$_temp0';
  }

  @override
  String get quickCreate => 'Neu';

  @override
  String get quickCreateTitle => 'Schnell anlegen';

  @override
  String get quickCreateTask => 'Aufgabe';

  @override
  String get quickCreateEvent => 'Termin';

  @override
  String get quickCreateShopping => 'Einkauf';

  @override
  String get quickCreateNote => 'Notiz';

  @override
  String get budgetSortLabel => 'Sortierung';

  @override
  String get budgetSortDate => 'Nach Datum';

  @override
  String get budgetSortAmount => 'Nach Betrag';

  @override
  String get budgetSubNone => 'Ohne Unterkategorie';

  @override
  String get budgetSubAll => 'Alle';

  @override
  String get budgetLoanSortLabel => 'Sortierung';

  @override
  String get budgetLoanSortStart => 'Nach Beginn';

  @override
  String get budgetLoanSortRate => 'Höchster Zinssatz zuerst';

  @override
  String get budgetLoanSortBalance => 'Kleinste Restschuld zuerst';

  @override
  String get budgetLoanStatusActive => 'Aktiv';

  @override
  String get budgetLoanStatusPaid => 'Bezahlt';

  @override
  String get budgetLoanStatusAll => 'Alle';

  @override
  String get budgetLoanStatusEmpty => 'Kein Darlehen in dieser Auswahl.';

  @override
  String get budgetExportRange => 'CSV für einen Zeitraum';

  @override
  String budgetTrendDelta(String amount, String month) {
    return '$amount ggü. $month';
  }

  @override
  String budgetTrendSame(String month) {
    return 'wie $month';
  }

  @override
  String budgetTrendExpenses(String text) {
    return 'Ausgaben $text';
  }

  @override
  String budgetTrendIncome(String text) {
    return 'Einnahmen $text';
  }

  @override
  String get vitalTrendDay => 'Tag';

  @override
  String get taskFilterRecent => 'Zuletzt verwendet';

  @override
  String get issueForeignSeries =>
      'Diese Aufgabe wiederholt sich in einer anderen App. Hake sie dort ab, damit die Serie weiterläuft.';

  @override
  String get preventionIcon => 'Symbol';

  @override
  String get preventionIconChoose => 'Symbol wählen';

  @override
  String get eventVisitTitle => 'Besuch der Haushaltshilfe';

  @override
  String get eventVisitHint => 'Zeiten und Aufgaben stehen beim Besuch.';

  @override
  String get twoFactorDownloadCodes => 'Als Datei';

  @override
  String contactPhonePreview(String value) {
    return 'Vorschau: $value';
  }

  @override
  String get contactPhoneImplausible =>
      'Diese Nummer wirkt unvollständig – sie wird trotzdem gespeichert.';

  @override
  String get folderUploadEachFile => 'Je Datei';

  @override
  String get folderUploadFileSkip => 'Wird übersprungen';

  @override
  String folderUploadFileBoth(String name) {
    return 'Kommt als „$name“ dazu';
  }

  @override
  String get searchPlaces => 'Seiten';

  @override
  String get searchSettings => 'Einstellungen';

  @override
  String get searchActions => 'Aktionen';

  @override
  String searchActionNew(String name) {
    return 'Neu: $name';
  }

  @override
  String searchInArea(String area, String page) {
    return '$area · $page';
  }

  @override
  String get newLabelContact => 'Kontakt';

  @override
  String get newLabelBirthday => 'Geburtstag';

  @override
  String get newLabelDocument => 'Dokument';

  @override
  String get newLabelRecipe => 'Rezept';

  @override
  String get newLabelInventory => 'Gegenstand';

  @override
  String get newLabelBudget => 'Eintrag';

  @override
  String cycleImportRowStart(int row, String value) {
    return 'Zeile $row: Beginn „$value“ ist kein gültiges Datum (JJJJ-MM-TT oder TT.MM.JJJJ).';
  }

  @override
  String cycleImportRowEnd(int row, String value) {
    return 'Zeile $row: Ende „$value“ ist kein gültiges Datum (JJJJ-MM-TT oder TT.MM.JJJJ).';
  }

  @override
  String cycleImportRowOrder(int row) {
    return 'Zeile $row: Das Ende liegt vor dem Beginn.';
  }

  @override
  String get contactLabelCell => 'Mobil';

  @override
  String get contactLabelWork => 'Arbeit';

  @override
  String get contactLabelHome => 'Privat';

  @override
  String get contactLabelFax => 'Fax';

  @override
  String get contactLabelMain => 'Hauptnummer';

  @override
  String get contactLabelPager => 'Pager';

  @override
  String budgetNetWorthAsOf(String date) {
    return 'Alle aktiven Konten, Stand $date';
  }

  @override
  String inventoryDateRemindLine(String when) {
    return 'Erinnerung $when';
  }

  @override
  String inventoryFailNameTakenBy(String name) {
    return 'So heißt intern schon die Kategorie „$name“. Wähle einen anderen Namen.';
  }

  @override
  String get wasteRhythmShortMonths =>
      'In Monaten mit weniger Tagen rückt die Abholung auf den letzten Tag des Monats vor.';

  @override
  String wasteRhythmNext(String days) {
    return 'Nächste Abholungen: $days';
  }

  @override
  String get wasteRhythmNextNone =>
      'In diesem Rhythmus steht keine Abholung mehr an.';

  @override
  String get shareAsWasteCalendar => 'Als Abfuhrkalender einlesen';

  @override
  String get shareCalendarHint =>
      'Eine Kalenderdatei kann auch die Abholtermine der Entsorgung füllen.';

  @override
  String scheduleExtraWhole(int count) {
    return 'Alle $count Tage ändern';
  }

  @override
  String scheduleExtraWholeSpan(String from, String to) {
    return '$from bis $to';
  }

  @override
  String schedulePatternHiddenFrom(String day, String name) {
    return 'Ab $day verdeckt von „$name“';
  }

  @override
  String taskRotationGone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count Personen der Rotation sind keine aktiven Mitglieder mehr. Mit „Übernehmen“ fallen sie aus der Rotation.',
      one: '1 Person der Rotation ist kein aktives Mitglied mehr. Mit „Übernehmen“ fällt sie aus der Rotation.',
    );
    return '$_temp0';
  }

  @override
  String taskRotationGoneShort(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nicht mehr aktiv',
      one: '1 nicht mehr aktiv',
    );
    return '$_temp0';
  }

  @override
  String get taskRepeatUnknown => 'Wiederholt sich';

  @override
  String get taskRepeatUnknownHint =>
      'Der Server führt die Aufgabe als wiederkehrend, nennt aber keine Regel. Lege hier eine fest, damit feststeht, wann sie wiederkommt.';

  @override
  String fileSizeBytes(String size) {
    return '$size B';
  }

  @override
  String fileSizeKilo(String size) {
    return '$size kB';
  }

  @override
  String fileSizeMega(String size) {
    return '$size MB';
  }

  @override
  String get wallDispAddressNote =>
      'Das ist die Adresse, unter der diese App den Server erreicht. Erreicht das Tablet ihn anders, etwa nur im Heimnetz, nimm dort seine Adresse mit /pair am Ende.';

  @override
  String get pantryFailTakeUnsupported =>
      'Dieser Server kann das Entnehmen noch nicht. Ändere die Menge im Formular, oder aktualisiere Yuvomi auf dem Server.';

  @override
  String get subscriptionTooMany =>
      'Der Kalender enthält zu viele Termine oder Wiederholungen und wird nicht übernommen.';

  @override
  String get recipePreparation => 'Zubereitung';

  @override
  String get healthMedEnded => 'Beendet';

  @override
  String get caldavCalendarGone =>
      'Diesen Kalender gibt es in dem Konto nicht mehr.';

  @override
  String get serverInsecureRefused =>
      'Außerhalb des Heimnetzes verbindet sich die App nur über https://, damit niemand Passwort und Daten mitliest.';

  @override
  String get scanOpen => 'QR-Code scannen';

  @override
  String get scanHint =>
      'Halte die Kamera auf den QR-Code. Du findest ihn in der Web-App unter Einstellungen → Konto → Angemeldete Geräte.';

  @override
  String get scanForeign => 'Dieser QR-Code ist nicht von Yuvomi.';

  @override
  String get scanNoCamera =>
      'Dieses Gerät hat keine Kamera. Gib Adresse und Code von Hand ein.';

  @override
  String get scanFailed =>
      'Die Kamera ließ sich nicht starten. Versuche es noch einmal, oder gib Adresse und Code von Hand ein.';

  @override
  String get cameraDenied =>
      'Die Kamera ist für die App nicht erlaubt. Gib sie in den Einstellungen des Geräts frei.';

  @override
  String get privacyTitle => 'Datenschutz';

  @override
  String privacyNoBrowser(String url) {
    return 'Hier lässt sich keine Webseite öffnen. Die Datenschutzerklärung steht unter $url.';
  }

  @override
  String mealTransferRaised(int count) {
    return 'Schon auf der Liste, Menge erhöht: $count.';
  }

  @override
  String get mealTransferAmountsUndone =>
      'Mengen auf der Einkaufsliste zurückgesetzt.';

  @override
  String shoppingImportMealsPreviewRaised(int count) {
    return 'Schon auf der Liste, Menge wird erhöht: $count.';
  }

  @override
  String get yearlyDayAnniversary => 'Jahrestag';

  @override
  String get yearlyDayMemorial => 'Gedenktag';

  @override
  String get yearlyDayOther => 'Anderer Jahrestag';

  @override
  String yearlyDayYears(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Jahre',
      one: '1 Jahr',
    );
    return '$_temp0';
  }

  @override
  String yearlyDayNextOn(String date) {
    return 'Nächstes Mal am $date';
  }

  @override
  String get yearlyDayEditTitle => 'Eintrag bearbeiten';

  @override
  String get yearlyDayDeleteTitle => 'Eintrag löschen?';

  @override
  String get yearlyDayUpdated => 'Eintrag aktualisiert.';

  @override
  String get yearlyDayDeleted => 'Eintrag gelöscht.';

  @override
  String get yearlyDayOpen => 'Eintrag öffnen';

  @override
  String get yearlyDayReminderTime =>
      'Erinnert wird um 12 Uhr, nur die Person, die den Eintrag angelegt hat.';

  @override
  String get yearlyDayDate => 'Datum';

  @override
  String get yearlyDayKind => 'Art';

  @override
  String get yearlyDayBirthday => 'Geburtstag';

  @override
  String get yearlyDayNewTitle => 'Neuer Eintrag';

  @override
  String get yearlyDayCreated => 'Eintrag gespeichert.';

  @override
  String get yearlyDayPeople => 'Betrifft';

  @override
  String get birthdayPeopleHint =>
      'Alle sehen den Geburtstag weiter. Für den Filter hier und im Kalender. Leer lassen für alle.';

  @override
  String get yearlyDayPeopleHint =>
      'Alle sehen den Eintrag weiter. Für den Filter hier und im Kalender. Leer lassen für alle.';

  @override
  String get yearlyDayContactHint =>
      'Verknüpft diesen Eintrag mit einem Kontakt.';

  @override
  String get birthdaysOnlyMine => 'Nur meine';

  @override
  String get birthdaysOnlyMineEmpty => 'Keine Geburtstage für dich';

  @override
  String get birthdaysOnlyMineReset => 'Alle Geburtstage anzeigen';

  @override
  String get birthdayFailPersonMissing =>
      'Eine ausgewählte Person gehört nicht mehr zum Haushalt.';

  @override
  String eventAnniversaryOf(String name) {
    return 'Jahrestag: $name';
  }

  @override
  String eventAnniversaryYears(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Jahrestag: $name ($count Jahre)',
      one: 'Jahrestag: $name ($count Jahr)',
    );
    return '$_temp0';
  }

  @override
  String eventMemorialOf(String name) {
    return 'Gedenktag: $name';
  }

  @override
  String eventMemorialYears(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Gedenktag: $name ($count Jahre)',
      one: 'Gedenktag: $name ($count Jahr)',
    );
    return '$_temp0';
  }

  @override
  String eventYearlyDayOf(String name) {
    return 'Jährlicher Tag: $name';
  }

  @override
  String eventYearlyDayYears(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Jährlicher Tag: $name ($count Jahre)',
      one: 'Jährlicher Tag: $name ($count Jahr)',
    );
    return '$_temp0';
  }

  @override
  String get mealsStart => 'Beginn';

  @override
  String mealsUsualTime(String time) {
    return 'wie üblich ($time)';
  }

  @override
  String get mealsUsualTimeSet => 'Übliche Zeit nehmen';

  @override
  String get mealsDuration => 'Dauer (Minuten)';

  @override
  String get mealsDurationRead => 'Dauer';

  @override
  String mealsDurationValue(int minutes) {
    return '$minutes Min.';
  }

  @override
  String get mealsDurationInvalid =>
      'Gib eine Dauer von 1 bis 1440 Minuten ein.';

  @override
  String get mealsReminder => 'Erinnerung';

  @override
  String get mealsReminderSet => 'Erinnerung setzen';

  @override
  String get mealsReminderDate => 'Datum';

  @override
  String get mealsReminderTime => 'Uhrzeit';

  @override
  String get mealsReminderBadge => 'Erinnerung gesetzt';

  @override
  String get mealsReminderNote => 'Erinnerungshinweis';

  @override
  String get mealsReminderNoteHint => 'z. B. Fleisch auftauen';

  @override
  String get mealsReminderSingle =>
      'Gilt nur für diese geplante Mahlzeit, nicht für die ganze Serie.';

  @override
  String get mealsReminderReadOnly =>
      'Erinnerungen gehören zum Kalender. Ohne Schreibrecht dort bleibt diese Einstellung unverändert.';

  @override
  String get mealsReminderUnknown =>
      'Die Erinnerung ließ sich nicht laden. Sie bleibt, wie sie ist.';

  @override
  String get mealsReminderFailed =>
      'Die Mahlzeit ist gespeichert, die Erinnerung nicht.';

  @override
  String get mealsFailDayTaken =>
      'An diesem Tag steht schon eine Mahlzeit dieser Serie. Wähle einen anderen Tag.';

  @override
  String get feedMealsTitle => 'Feed für den Essensplan';

  @override
  String get feedMealsDescription =>
      'Abonniere die geplanten Mahlzeiten in deiner eigenen Kalender-App.';

  @override
  String get feedMealsHint =>
      'Wer diesen Link kennt, kann den Essensplan sehen, samt Rezepten, Notizen und wer kocht. Nur mit eigenen Geräten teilen.';

  @override
  String get eventRepeatNthLabel => 'An einem Wochentag im Monat';

  @override
  String eventRepeatNth(String choice) {
    String _temp0 = intl.Intl.selectLogic(choice, {
      'SU1': 'Am ersten Sonntag',
      'SU2': 'Am zweiten Sonntag',
      'SU3': 'Am dritten Sonntag',
      'SU4': 'Am vierten Sonntag',
      'SUlast': 'Am letzten Sonntag',
      'MO1': 'Am ersten Montag',
      'MO2': 'Am zweiten Montag',
      'MO3': 'Am dritten Montag',
      'MO4': 'Am vierten Montag',
      'MOlast': 'Am letzten Montag',
      'TU1': 'Am ersten Dienstag',
      'TU2': 'Am zweiten Dienstag',
      'TU3': 'Am dritten Dienstag',
      'TU4': 'Am vierten Dienstag',
      'TUlast': 'Am letzten Dienstag',
      'WE1': 'Am ersten Mittwoch',
      'WE2': 'Am zweiten Mittwoch',
      'WE3': 'Am dritten Mittwoch',
      'WE4': 'Am vierten Mittwoch',
      'WElast': 'Am letzten Mittwoch',
      'TH1': 'Am ersten Donnerstag',
      'TH2': 'Am zweiten Donnerstag',
      'TH3': 'Am dritten Donnerstag',
      'TH4': 'Am vierten Donnerstag',
      'THlast': 'Am letzten Donnerstag',
      'FR1': 'Am ersten Freitag',
      'FR2': 'Am zweiten Freitag',
      'FR3': 'Am dritten Freitag',
      'FR4': 'Am vierten Freitag',
      'FRlast': 'Am letzten Freitag',
      'SA1': 'Am ersten Samstag',
      'SA2': 'Am zweiten Samstag',
      'SA3': 'Am dritten Samstag',
      'SA4': 'Am vierten Samstag',
      'SAlast': 'Am letzten Samstag',
      'other': '',
    });
    return '$_temp0';
  }

  @override
  String get eventRepeatNthOrdinal => 'Vorkommen';

  @override
  String get eventRepeatNthWeekday => 'Wochentag';

  @override
  String eventRepeatNthFirst(String startDate, String firstDate) {
    return 'Das eingegebene Datum $startDate ist kein eigener Termin. Der erste Termin ist am $firstDate.';
  }

  @override
  String get eventMarkerToggle => 'Als Markierung anzeigen';

  @override
  String get eventMarkerHint =>
      'Zeichnet in der Monatsansicht ein schmales Band statt eines Eintrags und zählt nicht zu \"+N\" - nur hier, nicht bei deinem Kalenderanbieter.';

  @override
  String get eventMarkerDetail => 'Wird als schmales Band angezeigt';

  @override
  String get eventDuplicate => 'Duplizieren';

  @override
  String get eventCommentEventGone =>
      'Der Termin ist auf dem Server nicht mehr zu sehen.';

  @override
  String get ownCalendarNewEventsPeople => 'Personen für neue Termine';

  @override
  String get ownCalendarNewEventsVisibility => 'Sichtbarkeit neuer Termine';

  @override
  String get ownCalendarNewEventsHint =>
      'So startet ein neuer Termin in diesem Kalender. Bestehende Termine bleiben, wie sie sind.';

  @override
  String get calendarWeekForm => 'Darstellung der Woche';

  @override
  String get calendarWeekHours => 'Stunden';

  @override
  String get calendarWeekBlocks => 'Blöcke';

  @override
  String get calendarWeekPeople => 'Personen';

  @override
  String get calendarWholeFamily => 'Ganze Familie';

  @override
  String calendarWeekOfYear(String week) {
    return 'Kalenderwoche $week';
  }

  @override
  String calendarOpenDayOf(String date) {
    return 'Tagesansicht für $date öffnen';
  }

  @override
  String calendarNewEventAt(String where) {
    return 'Neuer Termin, $where';
  }

  @override
  String get calendarPrevDays => 'Vorherige Tage';

  @override
  String get calendarNextDays => 'Nächste Tage';

  @override
  String get caldavEdit => 'CalDAV-Konto bearbeiten';

  @override
  String get caldavEditAction => 'Bearbeiten';

  @override
  String get caldavPasswordKeepHint =>
      'Leer lassen, um das gespeicherte Passwort zu behalten.';

  @override
  String get caldavUpdated => 'Konto aktualisiert';

  @override
  String get caldavPasswordRequired =>
      'Für einen anderen Server oder Benutzernamen gib das Passwort erneut ein.';

  @override
  String get caldavAccountChanged =>
      'Das Konto wurde gerade an anderer Stelle geändert. Bitte erneut speichern.';

  @override
  String get holidayExtraTitle => 'Weitere Regionen';

  @override
  String get holidayExtraHint =>
      'Weitere Länder oder Regionen mit jeweils eigener Farbe hinzufügen. Die beiden Schalter oben gelten für alle Regionen.';

  @override
  String get holidayExtraEmpty => 'Keine weiteren Regionen hinzugefügt.';

  @override
  String get holidayExtraAdd => 'Region hinzufügen';

  @override
  String get holidayExtraAddTitle => 'Feiertagsregion hinzufügen';

  @override
  String get holidayExtraEditTitle => 'Feiertagsregion bearbeiten';

  @override
  String holidayExtraRemove(String region) {
    return '$region entfernen';
  }

  @override
  String get holidayExtraDuplicate => 'Diese Region ist bereits hinzugefügt.';

  @override
  String holidayExtraLimit(int max) {
    return 'Du kannst höchstens $max weitere Regionen hinzufügen.';
  }

  @override
  String get holidayExtraPrimaryRequired => 'Wähle zuerst oben ein Land aus.';

  @override
  String get holidayExtraCountryNone => 'Land auswählen';

  @override
  String get holidayCountryRequired => 'Bitte zuerst ein Land auswählen.';

  @override
  String get holidaySchoolRegionHint =>
      'Ohne Region erscheinen nur Schulferien, die im ganzen Land gelten. Wähle oben deine Region, um ihre Ferien zu sehen.';

  @override
  String get holidaySyncIncomplete =>
      'Gespeichert. Nicht alle Feiertage konnten geladen werden. Später wird es automatisch erneut versucht.';

  @override
  String calReauthNotice(String provider) {
    return '$provider: Anmeldung abgelaufen. Bis zum neuen Verbinden wird nicht synchronisiert.';
  }

  @override
  String get calReauthLater => 'Später';

  @override
  String categoryIconNamed(String name) {
    return 'Symbol für $name wählen';
  }

  @override
  String get categoryIconNew => 'Symbol für den neuen Eintrag wählen';

  @override
  String get categoryIconSaved => 'Symbol geändert';

  @override
  String get taskStatsRange => 'Zeitraum';

  @override
  String taskStatsDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Tage',
      one: '$count Tag',
    );
    return '$_temp0';
  }

  @override
  String get taskStatsPerDay => 'Erledigt pro Tag';

  @override
  String taskStatsMax(int count) {
    return 'Höchstwert: $count';
  }

  @override
  String get taskStatsNone => 'In diesen Tagen wurde nichts erledigt.';

  @override
  String get taskStatsLoadError => 'Statistik konnte nicht geladen werden';

  @override
  String get taskStatsFiltered =>
      'Die drei Zahlen folgen den Filtern deiner Aufgabenliste, das Diagramm nicht.';

  @override
  String get taskRoutinesView => 'Routinen';

  @override
  String get taskRoutineToggle => 'Routine';

  @override
  String get taskRoutineHint =>
      'Rückt weiter, statt überfällig zu werden, und bleibt aus dem Kalender heraus.';

  @override
  String get taskRoutineNeverDone => 'Noch nie erledigt';

  @override
  String taskRoutineLastDone(String date, String name) {
    return 'Zuletzt erledigt: $date von $name';
  }

  @override
  String taskRoutineLastDoneOn(String date) {
    return 'Zuletzt erledigt: $date';
  }

  @override
  String get taskRoutinesNow => 'Jetzt dran';

  @override
  String get taskRoutinesLater => 'Demnächst';

  @override
  String get taskRoutinesEmpty => 'Noch keine Routinen';

  @override
  String get taskRoutinesEmptyHint =>
      'Mache aus einer wiederkehrenden Aufgabe eine Routine oder lege hier eine neue an.';

  @override
  String taskRoutineWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Wartet seit $count Tagen',
      one: 'Wartet seit $count Tag',
    );
    return '$_temp0';
  }

  @override
  String taskRoutineInDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'In $count Tagen',
      one: 'In $count Tag',
    );
    return '$_temp0';
  }

  @override
  String get taskTemplateSave => 'Als Vorlage speichern';

  @override
  String get taskTemplateName => 'Name der Vorlage';

  @override
  String get taskTemplateSaved => 'Vorlage gespeichert.';

  @override
  String get taskTemplateSavedPrivate =>
      'Vorlage gespeichert. Nur du kannst sie sehen.';

  @override
  String get taskTemplateNew => 'Neu aus Vorlage';

  @override
  String get taskTemplatesEmpty => 'Noch keine Vorlagen';

  @override
  String get taskTemplatesEmptyHint =>
      'Öffne eine Aufgabe und wähle „Als Vorlage speichern“.';

  @override
  String taskTemplateSteps(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Teilschritte',
      one: '1 Teilschritt',
    );
    return '$_temp0';
  }

  @override
  String taskTemplateDeleteAsk(String name) {
    return 'Vorlage „$name“ löschen?';
  }

  @override
  String get taskTemplateGone => 'Diese Vorlage gibt es nicht mehr.';

  @override
  String get taskTemplateTooLarge =>
      'Diese Aufgabe ist zu groß für eine Vorlage: höchstens 100 Teilschritte, jeder Titel höchstens 200 Zeichen.';

  @override
  String get taskTemplateCreated => 'Aufgabe erstellt.';

  @override
  String get pantryPurchased => 'Kaufdatum';

  @override
  String get pantryBoughtToday => 'Heute gekauft';

  @override
  String get pantryBoughtYesterday => 'Gestern gekauft';

  @override
  String pantryBoughtDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Vor $count Tagen gekauft',
      one: 'Vor $count Tag gekauft',
    );
    return '$_temp0';
  }

  @override
  String get pantryEditProduct => 'Produkt bearbeiten';

  @override
  String get pantryProductEditHint =>
      'Name, Einheit und Kategorie gelten für alle Chargen dieses Produkts. Eine neue Einheit lässt die Mengen, wie sie sind.';

  @override
  String get pantryProductUpdated => 'Produkt aktualisiert.';

  @override
  String get pantryMergeProduct => 'Mit anderem Produkt zusammenführen';

  @override
  String pantryMergeTitle(String name) {
    return '$name zusammenführen';
  }

  @override
  String get pantryMergeTarget => 'Zusammenführen mit';

  @override
  String pantryMergeHint(String name) {
    return 'Die Chargen und Rezept-Verknüpfungen von $name gehen an das gewählte Produkt, das seinen Namen behält. $name wird danach entfernt. Das lässt sich nicht rückgängig machen.';
  }

  @override
  String get pantryMergeAction => 'Zusammenführen';

  @override
  String pantryMerged(String name, String target) {
    return '$name mit $target zusammengeführt.';
  }

  @override
  String pantryProductExistsMerge(String target, String name) {
    return '$target gibt es in dieser Einheit schon. $name damit zusammenführen?';
  }

  @override
  String pantryDeleteProductConfirm(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$name mit seinen $count Chargen löschen?',
      one: '$name mit seiner Charge löschen?',
    );
    return '$_temp0';
  }

  @override
  String get pantryDeleteProductDetail =>
      'Mit ihm gehen die Ablauf-Erinnerungen seiner Chargen und seine Verknüpfungen in Rezepten.';

  @override
  String pantryProductDeletedWithBatches(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Produkt $name gelöscht, samt seinen $count Chargen.',
      one: 'Produkt $name gelöscht, samt seiner Charge.',
    );
    return '$_temp0';
  }

  @override
  String get pantryErrorProductUnits =>
      'Die beiden Produkte haben verschiedene Einheiten. Ändere zuerst die Einheit von einem der beiden.';

  @override
  String get pantryErrorBatchesChanged =>
      'Die Chargen dieses Produkts haben sich inzwischen geändert, deshalb wurde es nicht gelöscht.';

  @override
  String get pantryErrorProductExists =>
      'Ein anderes Produkt hat schon diesen Namen und diese Einheit.';

  @override
  String get pantrySimilarOnly =>
      'Nichts passt genau. Diese Namen sind ähnlich.';

  @override
  String get pantryNewCategory => 'Neue Kategorie';

  @override
  String get pantryNewCategoryPrompt => 'Neue Kategorie (gilt auch im Einkauf)';

  @override
  String get pantryImportTarget => 'Vorratszeile';

  @override
  String get pantryImportTargetAuto => 'Automatisch';

  @override
  String get pantryImportTargetAutoHint =>
      'Zur passenden Zeile am Lagerort dazu, sonst als neue Zeile';

  @override
  String get pantryImportTargetNew => 'Neue Zeile anlegen';

  @override
  String get pantryImportTargetNewHint =>
      'Legt eine eigene Vorratszeile ohne Zusammenführen an';

  @override
  String get pantryImportTargetSearch => 'Alle Vorratszeilen durchsuchen';

  @override
  String get pantryImportTargetNone =>
      'Keine passenden Vorratszeilen gefunden.';

  @override
  String get pantryImportTargetOtherUnit => 'Andere Einheit';

  @override
  String pantryImportTargetUnitError(String targetUnit, String entryUnit) {
    return 'Die gewählte Zeile nutzt $targetUnit, nicht $entryUnit. Ändere die Einheit oder lege eine neue Zeile an.';
  }

  @override
  String get pantryImportTargetGone =>
      'Die gewählte Vorratszeile gibt es nicht mehr. Wähle eine andere.';

  @override
  String get pantryImportBestBefore => 'MHD (optional)';

  @override
  String get pantryImportSplit => 'Aufteilen';

  @override
  String get pantryImportSplitHint =>
      'Einen Teil woanders lagern oder mit einem anderen MHD';

  @override
  String get pantryImportSplitRemove => 'Teil entfernen';

  @override
  String get shoppingPlannedStoreLabel => 'Geplanter Laden';

  @override
  String get shoppingShopFilterLabel => 'Nach Laden filtern';

  @override
  String get shoppingShopFilterAll => 'Alle Läden';

  @override
  String get shoppingShopFilterNone => 'Ohne Laden';

  @override
  String get shoppingGroupByLabel => 'Gruppierung';

  @override
  String get shoppingGroupByAisle => 'Nach Gang';

  @override
  String get shoppingGroupByShop => 'Nach Laden';

  @override
  String get shoppingNoItemsForShop => 'Keine Artikel für diesen Laden.';

  @override
  String get shoppingShowAllShops => 'Alle Läden zeigen';

  @override
  String get shoppingUsualTitle => 'Meist zu Hause';

  @override
  String get shoppingUsualHint =>
      'Zutaten, die meist zu Hause sind, bleiben standardmäßig von der Liste. Einzeln lassen sie sich trotzdem anhaken.';

  @override
  String get shoppingUsualPlaceholder => 'z. B. Salz';

  @override
  String get shoppingUsualEmpty => 'Noch keine Zutaten markiert.';

  @override
  String shoppingUsualRemove(String name) {
    return '$name entfernen';
  }

  @override
  String get shoppingUsuallyAtHome => 'Zu Hause';

  @override
  String get shoppingImportMealsChoose =>
      'Was ihr nicht braucht, könnt ihr abwählen.';

  @override
  String get shoppingImportMealsNoneChosen => 'Keine Zutat ausgewählt.';

  @override
  String kitchenTransferUsualSkipped(int count) {
    return '$count weggelassen (meist zu Hause).';
  }

  @override
  String get kitchenTransferAllUsual =>
      'Nichts zu übernehmen: Was noch offen ist, ist meist zu Hause.';

  @override
  String get recipePreparationHint => 'Ein Schritt je Zeile';

  @override
  String get recipeNutrition => 'Nährwerte je Portion';

  @override
  String get recipeNutritionHint =>
      'Für eine Portion, wie auf der Packung oder in der Quelle angegeben. Feld leer lassen, wenn unbekannt; 0 heißt keine.';

  @override
  String get recipeNutritionInvalid =>
      'Gib eine Zahl von 0 bis 100000 ein oder lass das Feld leer.';

  @override
  String get recipeAte => 'Als gegessen erfassen';

  @override
  String recipeAteTitle(String name) {
    return '$name als gegessen erfassen';
  }

  @override
  String get recipeAtePortions => 'Gegessene Portionen';

  @override
  String get recipeAtePerson => 'Für wen';

  @override
  String get recipeAteMe => 'Ich';

  @override
  String get recipeAtePeopleUnknown =>
      'Die Personenliste konnte nicht geladen werden. Dieser Eintrag wird für dich erfasst.';

  @override
  String get recipeAtePortionsInvalid => 'Gib 0,01 bis 99 Portionen ein.';

  @override
  String recipeAteDone(String name) {
    return '$name als gegessen erfasst';
  }

  @override
  String get recipeAteNeedsServings =>
      'Bearbeite zuerst das Rezept und trage ein, wie viele Portionen es ergibt.';

  @override
  String recipeAteNeedsServingsSource(String provider) {
    return 'Trage zuerst in $provider ein, wie viele Portionen das Rezept ergibt.';
  }

  @override
  String get recipeCookable => 'Kochbar';

  @override
  String recipeCookableCount(int count) {
    return 'Kochbar ($count)';
  }

  @override
  String recipeStockIn(int count) {
    return 'Vorrätig: $count';
  }

  @override
  String recipeStockOut(int count) {
    return 'Aufgebraucht: $count';
  }

  @override
  String recipeStockUnknown(int count) {
    return 'Bestand unbekannt: $count';
  }

  @override
  String get recipeStockBadgeIn => 'Vorrätig';

  @override
  String get recipeStockBadgeOut => 'Aufgebraucht';

  @override
  String get recipeImportUrl => 'Von URL importieren';

  @override
  String get recipeImport => 'Importieren';

  @override
  String get recipeImportLoading => 'Rezept wird geladen…';

  @override
  String get recipeImportDone =>
      'Rezept geladen. Bitte Angaben vor dem Speichern prüfen.';

  @override
  String recipeImportDuplicate(String title) {
    return 'Ein Rezept mit diesem Link existiert bereits: „$title“.';
  }

  @override
  String get recipeImportInvalidUrl =>
      'Bitte eine gültige http://- oder https://-Adresse eingeben.';

  @override
  String get recipeImportBlocked =>
      'Diese Adresse verweist auf ein privates oder gesperrtes Netzwerk und darf nicht abgerufen werden.';

  @override
  String get recipeImportNoRecipe =>
      'Auf dieser Seite wurde kein Rezept gefunden.';

  @override
  String get recipeImportNotHtml => 'Diese Seite ist kein HTML-Dokument.';

  @override
  String get recipeImportTooLarge => 'Diese Seite ist zum Importieren zu groß.';

  @override
  String recipeImportHttpStatus(String status) {
    return 'Die Webseite hat mit HTTP $status geantwortet.';
  }

  @override
  String get recipeImportTimeout =>
      'Die Webseite hat zu lange nicht geantwortet.';

  @override
  String get recipeImportUnreachable =>
      'Die Webseite konnte nicht erreicht werden.';

  @override
  String get recipeImportTooMany =>
      'Zu viele Importe hintereinander. Warte ein paar Minuten.';

  @override
  String get recipeImportOffline =>
      'Keine Verbindung zum Server. Ohne Netz lässt sich kein Rezept laden.';

  @override
  String get recipeImportUnanswered =>
      'Der Server hat nicht geantwortet. Versuche es noch einmal.';

  @override
  String get recipeImportReplaceTitle => 'Eingaben ersetzen?';

  @override
  String get recipeImportReplaceDetail =>
      'Was du schon eingetragen hast, wird durch das Rezept der Webseite ersetzt.';

  @override
  String get recipeImportReplace => 'Ersetzen';

  @override
  String get recipeImportTruncated =>
      'Die Seite enthält mehr, als übernommen werden konnte. Vergleiche Zutaten und Zubereitung mit dem Original.';

  @override
  String get budgetSeriesEndsOn => 'Endet am (optional)';

  @override
  String get budgetSeriesEndTitle => 'Diese Serie endet am ...';

  @override
  String get budgetSeriesEndOnHint =>
      'Die Buchung an diesem Tag bleibt, danach entstehen keine mehr. Spätere offene Buchungen werden entfernt, bestätigte und vor heute gebuchte bleiben. Leer lassen für kein Ende.';

  @override
  String get budgetSeriesEndNone => 'Kein Ende';

  @override
  String get budgetSeriesEndClear => 'Ende entfernen';

  @override
  String budgetSeriesUntil(String date) {
    return 'bis $date';
  }

  @override
  String get budgetSeriesSaved => 'Serie gespeichert';

  @override
  String get budgetSeriesEndNotRunning =>
      'Diese Serie ist bereits abgeschaltet. Es wurde nichts geändert.';

  @override
  String get budgetSeriesEndEarly =>
      'Das Enddatum darf nicht vor dem Startdatum liegen.';

  @override
  String budgetSeriesEndEarlyDay(String date) {
    return 'Diese Serie beginnt am $date. Wähle diesen Tag oder einen späteren.';
  }

  @override
  String get budgetSplitToggle => 'Diese Ausgabe aufteilen';

  @override
  String get budgetSplitToggleHint =>
      'Legt zusätzlich eine geteilte Ausgabe an. Gespeichert wird nur, wenn beides gespeichert werden kann. Alle in der Gruppe sehen Titel, Betrag, Datum und Kategorie.';

  @override
  String get budgetSplitGroup => 'Gruppe';

  @override
  String get budgetSplitFailed =>
      'Die Aufteilung konnte nicht gespeichert werden, deshalb wurde nichts hinzugefügt.';

  @override
  String get budgetSplitNotMember =>
      'Du, wer bezahlt hat oder jemand aus der Aufteilung gehört nicht zu dieser Gruppe, deshalb wurde nichts hinzugefügt. Wähle eine andere Gruppe oder prüfe ihre Mitglieder.';

  @override
  String get budgetSplitArchived =>
      'Diese Gruppe ist archiviert, deshalb wurde nichts hinzugefügt. Wähle eine andere Gruppe.';

  @override
  String get budgetSplitAdded => 'Buchung hinzugefügt und aufgeteilt';

  @override
  String get splitExportCsv => 'Als CSV teilen';

  @override
  String get splitExportJson => 'Als JSON teilen';

  @override
  String get splitExportFailed => 'Die Gruppe ließ sich nicht weitergeben.';

  @override
  String get splitIncomeAdd => 'Als Einnahme';

  @override
  String get splitIncomeTitle => 'Ausgleich als Einnahme im Budget anlegen?';

  @override
  String splitIncomeHint(String payer, String payee, String amount) {
    return '$payer an $payee, $amount. Bestätige, um dies als Einnahme im Budget zu erfassen, oder überspringe den Schritt.';
  }

  @override
  String splitIncomeEntryTitle(String payer) {
    return 'Ausgleich von $payer';
  }

  @override
  String splitIncomeLoadFailed(String action, String section) {
    return 'Zahlung gespeichert. Der Schritt „$action“ konnte nicht geladen werden, du findest ihn unter „$section“.';
  }

  @override
  String get splitIncomeOwner => 'Person';

  @override
  String splitIncomeCurrency(String currency) {
    return 'Diese Einnahme wird in einer anderen Währung als $currency gebucht. Passe den Betrag bei Bedarf an.';
  }

  @override
  String get splitIncomeLinked => 'Im Budget';

  @override
  String get splitIncomeLinkedEdited => 'Im Budget (bearbeitet)';

  @override
  String splitIncomeEditedWarning(String title, String amount, String date) {
    return 'Die verknüpfte Budget-Einnahme „$title“ ($amount, $date) wurde nach dem Anlegen geändert.';
  }

  @override
  String splitIncomeRemove(String title, String amount, String date) {
    return 'Verknüpfte Budget-Einnahme „$title“ ($amount, $date) ebenfalls entfernen';
  }

  @override
  String splitIncomeRemoveEdited(String title, String amount, String date) {
    return 'Bearbeitete Budget-Einnahme „$title“ ($amount, $date) trotzdem entfernen';
  }

  @override
  String splitIncomeKept(String title, String amount, String date) {
    return 'Die verknüpfte Budget-Einnahme „$title“ ($amount, $date) bleibt unverändert, da du sie nicht löschen darfst.';
  }

  @override
  String get splitIncomeAdded => 'Als Einnahme im Budget eingetragen.';

  @override
  String get splitIncomeExists =>
      'Diese Zahlung steht schon als Einnahme im Budget.';

  @override
  String get splitIncomeReversed => 'Diese Zahlung ist storniert.';

  @override
  String get splitIncomeEdited =>
      'Die Einnahme wurde inzwischen geändert. Die Zahlung ist noch nicht storniert, prüfe die Einnahme und versuche es erneut.';

  @override
  String get splitIncomeTied =>
      'Die Einnahme gehört inzwischen zu einer Umbuchung oder einer Darlehensrate und lässt sich hier nicht entfernen. Die Zahlung ist noch nicht storniert.';

  @override
  String get splitRecurringReasonFormerMember =>
      'Der Zahler oder eine beteiligte Person ist ein ehemaliges Mitglied.';

  @override
  String get budgetSubscriptionAutoRenew => 'Verlängert sich automatisch';

  @override
  String get budgetSubscriptionAutoRenewHint =>
      'Jede Zahlung wird an ihrem Fälligkeitstag gebucht.';

  @override
  String get budgetSubscriptionAutoRenewHintUnbooked =>
      'Am Fälligkeitstag rückt das Zahlungsdatum von selbst weiter.';

  @override
  String get budgetSubscriptionBookExpense => 'Als Ausgabe buchen';

  @override
  String get budgetSubscriptionBookExpenseHint =>
      'Jede Zahlung steht als Ausgabe im Budget.';

  @override
  String get budgetSubscriptionNotBooked => 'Nicht als Ausgabe gebucht';

  @override
  String get budgetSubscriptionRunning => 'Aktiv';

  @override
  String get budgetSubscriptionRunningHint =>
      'Zählt in den Monatskosten und in der Prognose. Ausschalten pausiert es.';

  @override
  String get budgetSubscriptionNoExchangeRate =>
      'Für die Währung des Kontos ist kein Wechselkurs bekannt. Wähle am Abonnement ein anderes Konto oder keins.';

  @override
  String get budgetSubscriptionHistorySwitch => 'Frühere Zahlungen nachtragen';

  @override
  String get budgetSubscriptionHistorySwitchHint =>
      'Nach dem Speichern wählst du einen Zeitraum und prüfst jede Zahlung, bevor sie eingetragen wird.';

  @override
  String get budgetSubscriptionHistoryTitle => 'Frühere Zahlungen';

  @override
  String budgetSubscriptionHistoryIntro(String name) {
    return 'Zahlungen von $name, die vor dem Erfassen fällig waren. Eingetragen wird erst nach deiner Bestätigung.';
  }

  @override
  String get budgetSubscriptionHistoryFrom => 'Von';

  @override
  String get budgetSubscriptionHistoryTo => 'Bis';

  @override
  String budgetSubscriptionHistoryPrice(String currency) {
    return 'Preis je Zahlung ($currency)';
  }

  @override
  String get budgetSubscriptionHistoryPriceHint =>
      'Hat sich der Preis geändert, trage je Preis einen Zeitraum nach.';

  @override
  String get budgetSubscriptionHistoryPriceMissing => 'Gib den Preis ein.';

  @override
  String budgetSubscriptionHistoryDateInvalid(String date) {
    return 'Wähle ein Datum bis $date.';
  }

  @override
  String get budgetSubscriptionHistoryShow => 'Zahlungen anzeigen';

  @override
  String budgetSubscriptionHistoryStatusLabel(String date) {
    return 'Status der Zahlung am $date';
  }

  @override
  String get budgetSubscriptionHistoryPaid => 'Bezahlt';

  @override
  String get budgetSubscriptionHistoryPending => 'Noch offen';

  @override
  String get budgetSubscriptionHistorySkip => 'Auslassen';

  @override
  String get budgetSubscriptionHistoryExisting => 'Bereits erfasst';

  @override
  String get budgetSubscriptionHistorySimilar =>
      'An diesem Tag oder kurz davor oder danach steht schon ein passender Eintrag.';

  @override
  String get budgetSubscriptionHistoryCounted =>
      'Schon gezählt, aber nicht gebucht.';

  @override
  String budgetSubscriptionHistoryConverted(String from, String to) {
    return 'Von $from in $to zum heutigen Kurs umgerechnet, nicht zum Kurs des jeweiligen Tages.';
  }

  @override
  String get budgetSubscriptionHistoryArchived =>
      'Das Konto ist archiviert: Die Einträge werden ohne Konto angelegt.';

  @override
  String get budgetSubscriptionHistoryBalance =>
      'Bezahlte Zahlungen senken den Kontostand. Sind sie im Startsaldo schon berücksichtigt, passe ihn danach an.';

  @override
  String budgetSubscriptionHistoryCompletes(String date) {
    return 'Damit ist das Abo abgeschlossen: Die Zahlung am $date wird nicht mehr erwartet.';
  }

  @override
  String budgetSubscriptionHistoryEmpty(String date) {
    return 'In diesem Zeitraum ist keine Zahlung fällig. Zahlungen ab dem $date werden als verlängert markiert.';
  }

  @override
  String get budgetSubscriptionHistoryErrorRange =>
      'Der Zeitraum muss ab 1900 beginnen und darf nicht nach seinem Ende anfangen.';

  @override
  String get budgetSubscriptionHistoryErrorNotPast =>
      'Nachtragen lassen sich nur Zahlungen vor heute.';

  @override
  String get budgetSubscriptionHistoryErrorTooLong =>
      'Dieser Zeitraum enthält zu viele Zahlungen. Wähle einen kürzeren.';

  @override
  String get budgetSubscriptionHistoryErrorTooMany =>
      'Das sind mehr Zahlungen, als dem Abo noch bleiben.';

  @override
  String get budgetSubscriptionHistoryErrorChanged =>
      'Das Abo hat sich inzwischen geändert. Prüfe die Zahlungen noch einmal.';

  @override
  String get budgetSubscriptionHistoryErrorNotBooked =>
      'Dieses Abo wird nicht als Ausgabe gebucht.';

  @override
  String budgetSubscriptionHistoryAdd(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Zahlungen eintragen',
      one: '$count Zahlung eintragen',
    );
    return '$_temp0';
  }

  @override
  String budgetSubscriptionHistoryAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Zahlungen eingetragen.',
      one: '$count Zahlung eingetragen.',
    );
    return '$_temp0';
  }

  @override
  String budgetSubscriptionHistoryRemaining(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Noch $count Zahlungen, bis das Abo endet.',
      one: 'Noch $count Zahlung, bis das Abo endet.',
    );
    return '$_temp0';
  }

  @override
  String get budgetImportTitle => 'CSV importieren';

  @override
  String get budgetImportIntro =>
      'Lies die CSV-Datei ein, die deine Bank exportiert. Vor der Vorschau wird nichts gespeichert.';

  @override
  String get budgetImportFile => 'CSV-Datei';

  @override
  String get budgetImportSubmit => 'Importieren';

  @override
  String get budgetImportDescription => 'Beschreibung';

  @override
  String get budgetImportDateFormat => 'Datumsformat';

  @override
  String get budgetImportDecimal => 'Zahlenformat';

  @override
  String get budgetImportIdentity => 'Duplikate erkennen an';

  @override
  String get budgetImportDateIso => 'Jahr-Monat-Tag (2026-12-31)';

  @override
  String get budgetImportDateDmy => 'Tag zuerst (31.12.2026)';

  @override
  String get budgetImportDateMdy => 'Monat zuerst (12/31/2026)';

  @override
  String get budgetImportAmountSigned => 'Betrag (mit Vorzeichen)';

  @override
  String get budgetImportDebit => 'Ausgang (Soll)';

  @override
  String get budgetImportCredit => 'Eingang (Haben)';

  @override
  String get budgetImportSeparator => 'Spaltentrennzeichen';

  @override
  String get budgetImportTab => 'Tabulator';

  @override
  String get budgetImportRecognised =>
      'Dieses Dateiformat ist bekannt. Prüfe die Vorschau und importiere dann.';

  @override
  String get budgetImportOwnExport =>
      'Das ist ein Export aus Yuvomi, aber keine Sicherung. Von Hand eingetragene Buchungen kommen ein zweites Mal dazu.';

  @override
  String budgetImportSign(String column) {
    return 'Übliches Vorzeichen - $column';
  }

  @override
  String get budgetImportSignHint =>
      'So steht eine normale Buchung in dieser Spalte. Das andere Vorzeichen zählt als Erstattung oder Rückbuchung.';

  @override
  String get budgetImportMappingSave => 'Zuordnung als Datei speichern';

  @override
  String get budgetImportMappingLoad => 'Zuordnungsdatei laden';

  @override
  String get budgetImportMappingInvalid => 'Das ist keine Zuordnungsdatei.';

  @override
  String get budgetImportMappingOtherFormat =>
      'Diese Zuordnung gehört zu einer Datei mit anderen Spalten.';

  @override
  String budgetImportMissing(String fields) {
    return 'Noch zu wählen: $fields';
  }

  @override
  String get budgetImportPreview => 'Vorschau';

  @override
  String budgetImportPreviewCount(String ready, String failed) {
    return 'Bereit zum Import: $ready, fehlerhaft: $failed';
  }

  @override
  String budgetImportResult(
    int total,
    String imported,
    String skipped,
    String failed,
  ) {
    return 'Zu importierende Datensätze: $total; importiert: $imported; übersprungen: $skipped; Fehler: $failed';
  }

  @override
  String budgetImportLogLine(String line, String reason) {
    return 'Zeile $line: $reason';
  }

  @override
  String get budgetImportReasonAbove => 'steht über der Kopfzeile';

  @override
  String get budgetImportReasonColumns => 'falsche Spaltenzahl';

  @override
  String get budgetImportReasonDate => 'das Datum ist nicht lesbar';

  @override
  String get budgetImportReasonAmount => 'der Betrag ist nicht lesbar';

  @override
  String get budgetImportReasonTitle => 'die Beschreibung ist leer';

  @override
  String get budgetImportReasonCategory => 'unbekannte Kategorie';

  @override
  String get budgetImportReasonCurrency =>
      'andere Währung als das gewählte Konto oder das Budget';

  @override
  String get budgetImportReasonDuplicate => 'bereits importiert';

  @override
  String budgetImportTooLarge(String max) {
    return 'Die Datei ist zu groß. Ein Import fasst höchstens $max Zeilen und 1 MB.';
  }

  @override
  String get budgetImportRequestTooLarge =>
      'Die Texte in dieser Datei sind zusammen zu lang für einen Import. Teile die Datei auf und importiere die Teile einzeln.';

  @override
  String get budgetImportNoRows =>
      'In dieser Datei wurden keine Zeilen gefunden.';

  @override
  String get budgetImportChooseFile => 'Wähle zuerst eine Datei.';

  @override
  String get budgetImportNothing => 'Keine Zeile kann importiert werden.';

  @override
  String get budgetImportChoose => 'Bitte wählen';

  @override
  String get budgetImportColumns => 'Spalten zuordnen';

  @override
  String get dailySummaryTitle => 'Tagesübersicht';

  @override
  String get dailySummarySwitch => 'Tagesübersicht senden';

  @override
  String get dailySummaryTime => 'Uhrzeit';

  @override
  String get dailySummaryHint =>
      'Einmal am Tag deine Termine und fälligen Aufgaben von heute. An leeren Tagen kommt nichts. Gilt für dein Konto: Dieses Gerät zeigt sie, solange „Erinnerungen an diesem Gerät“ an ist, außerdem Browser mit Push und deine eigenen Kanäle. Der Text kann auf dem Sperrbildschirm stehen.';

  @override
  String get dailySummaryChannelDescription =>
      'Einmal am Tag deine Termine und fälligen Aufgaben';

  @override
  String dailySummaryTasks(String titles) {
    return 'Aufgaben: $titles';
  }

  @override
  String get membersReactivate => 'Reaktivieren';

  @override
  String membersReactivateTitle(String name) {
    return '$name reaktivieren?';
  }

  @override
  String membersReactivateDetail(String name) {
    return '$name kann sich wieder als normales Mitglied mit dem bestehenden Passwort, der Authenticator-App oder per SSO anmelden. Früher eingerichtete Passkeys gelten sofort wieder. Falls nötig, lässt sich danach unter Bearbeiten ein neues Passwort setzen. Sitzungen, API-Tokens, Feed-Adressen, Wiederherstellungscodes, Push-Abos, eigene Benachrichtigungskanäle, offene Erinnerungen, offene Einladungen, persönliche DMS-Tokens, ausgehende Betreuungsrechte und pausierte Taschengeld-Pläne werden nicht automatisch wiederhergestellt.';
  }

  @override
  String membersReactivated(String name) {
    return '$name reaktiviert.';
  }

  @override
  String get membersAlreadyActive => 'Dieses Konto ist bereits aktiv.';

  @override
  String get membersFormerHint =>
      'Dieses Konto ist deaktiviert. Was es angelegt hat, bleibt erhalten.';

  @override
  String get membersLayoutReset => 'Layout zurücksetzen';

  @override
  String membersLayoutResetTitle(String name) {
    return 'Layout von $name zurücksetzen?';
  }

  @override
  String membersLayoutResetDetail(String name) {
    return 'Die eigene Übersichtsanordnung von $name wird gelöscht, sodass wieder die Vorgabe des Haushalts gilt - auch bei späteren Änderungen. Menüreihenfolge, Schnellzugriffe auf dem Handy und ausgeblendete Module kehren zum Standard zurück. Zugriffsrechte ändern sich nicht.';
  }

  @override
  String membersLayoutResetDone(String name) {
    return 'Das Layout von $name wurde zurückgesetzt.';
  }

  @override
  String get feedEndReaderDetail =>
      'Der Link liefert sofort nichts mehr. Du hast nur Lesezugriff und kannst ihn nicht selbst wieder einschalten.';

  @override
  String get contactsFamilyNameFirst =>
      'Bei Kontakten den Nachnamen zuerst anzeigen';

  @override
  String get contactsFamilyNameFirstHint =>
      'Gilt für alle im Haushalt, überall wo ein Kontakt steht. Gespeicherte Namen, der Export und CardDAV bleiben, wie sie sind.';

  @override
  String budgetMissingRate(String amounts) {
    return 'Nicht enthalten, weil ein Wechselkurs fehlt: $amounts';
  }

  @override
  String todayDosesOf(String name, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Dosen offen',
      one: '1 Dosis offen',
    );
    return '$name: $_temp0';
  }

  @override
  String todayDoseOfAt(String medication, String time) {
    return '$medication · $time';
  }

  @override
  String todayDoseOfOverdue(String medication, String time) {
    return '$medication · überfällig seit $time';
  }

  @override
  String rewardNoticeWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Anfragen warten auf deine Entscheidung.',
      one: 'Eine Anfrage wartet auf deine Entscheidung.',
    );
    return '$_temp0';
  }

  @override
  String get rewardNoticeApproved => 'Deine Prämie wurde freigegeben.';

  @override
  String get rewardNoticeRejected => 'Deine Prämie wurde abgelehnt.';

  @override
  String get rewardNoticeWithdrawalApproved =>
      'Deine Auszahlung wurde freigegeben.';

  @override
  String get rewardNoticeWithdrawalRejected =>
      'Deine Auszahlung wurde abgelehnt.';

  @override
  String get rewardNoticeDepositApproved =>
      'Deine Einzahlung wurde freigegeben.';

  @override
  String get rewardNoticeDepositRejected => 'Deine Einzahlung wurde abgelehnt.';

  @override
  String get quickAddEventHint =>
      'Tipp: z. B. „Zahnarzt Dienstag 16 Uhr“ füllt Datum und Uhrzeit vorab aus.';

  @override
  String get quickAddTaskHint =>
      'Tipp: z. B. „Steuer morgen 9 Uhr“ füllt Fälligkeit und Uhrzeit vorab aus.';

  @override
  String get quickAddApply => 'Übernehmen';

  @override
  String get quickAddApplied =>
      'Felder vorausgefüllt – bitte vor dem Speichern prüfen.';

  @override
  String quickAddAmount(String name, String quantity) {
    return '$name, $quantity';
  }

  @override
  String get quickAddAsTyped => 'Nicht trennen, so übernehmen wie getippt';

  @override
  String get copyAddress => 'Adresse kopieren';

  @override
  String get addressCopied => 'Adresse kopiert';

  @override
  String copyAddressNamed(String address) {
    return 'Adresse $address kopieren';
  }

  @override
  String get screensaverIdleNever => 'Nie';

  @override
  String get screensaverNightOnlyLabel => 'Nur in den Nachtstunden starten';

  @override
  String get screensaverNightOnlyHint =>
      'Außerhalb der Nachtstunden startet der Bildschirmschoner nicht von selbst. Von Hand lässt er sich immer starten. Gilt nur für dieses Gerät.';

  @override
  String get largeTextLabel => 'Größerer Text';

  @override
  String get largeTextHint =>
      'Nur für dich, auf jedem Gerät, auf dem du angemeldet bist.';

  @override
  String get eventEndWithoutTime => 'Ohne Uhrzeit';

  @override
  String get eventIcsSource =>
      'Aus einem abonnierten Kalender, der nur gelesen werden kann. Änderungen hier bleiben in Yuvomi.';

  @override
  String get eventIcsEdited => 'Dieser Termin wurde in Yuvomi geändert.';

  @override
  String get searchScheduleAlias => 'Stundenplan';

  @override
  String get remMapReleased =>
      'Zuordnung aktualisiert. Die bisherigen Einträge bleiben hier, werden aber nicht mehr abgeglichen.';

  @override
  String get caldavLastFailed => 'Zuletzt mit Fehlern';

  @override
  String get remStateUnknown => 'Unbekannt';

  @override
  String get remStateUnread =>
      'Wie der letzte Abgleich ausging, konnte nicht geladen werden.';

  @override
  String get remSyncFailed => 'Erinnerungssynchronisation fehlgeschlagen';

  @override
  String get caldavRunFailed => 'CalDAV-Synchronisation fehlgeschlagen';

  @override
  String get caldavRemoteAuth =>
      'Der Server hat die Anmeldung abgelehnt. Benutzername und Passwort prüfen.';

  @override
  String caldavRemoteStatus(String status) {
    return 'Der Server hat mit Status $status geantwortet.';
  }

  @override
  String get caldavRemoteUnreachable =>
      'Der Server ist nicht erreichbar. Die Adresse prüfen und ob der Server läuft.';

  @override
  String get caldavRemoteRedirect =>
      'Der Server verweist auf eine unverschlüsselte Adresse (http). Yuvomi folgt dem nicht, weil er mit https eingetragen ist.';

  @override
  String get caldavRemoteFailed => 'Die Anfrage an den Server ist gescheitert.';

  @override
  String get caldavCalendarUnreadable =>
      'Ein Kalender oder eine Liste ließ sich nicht lesen. Der Rest des Kontos wurde normal synchronisiert.';

  @override
  String get caldavNothingListed =>
      'Der Server hat keine Kalender oder Listen genannt, obwohl welche ausgewählt sind. Es wurde nichts synchronisiert.';

  @override
  String todaySplitOwe(String name) {
    return 'Du schuldest $name';
  }

  @override
  String todaySplitOwed(String name) {
    return '$name schuldet dir';
  }

  @override
  String budgetPlanTargetOf(String amount) {
    return 'von $amount';
  }

  @override
  String budgetPlanTargetSr(String amount, String percent) {
    return 'Ziel $amount, zu $percent ausgeschöpft';
  }

  @override
  String membersOpenTasks(int number) {
    return 'Noch zugewiesene offene Aufgaben: $number.';
  }

  @override
  String get splitMemberNoContacts =>
      'Dein Konto darf die Kontakte nicht lesen und deshalb niemanden daraus hinzufügen.';

  @override
  String get recipeIngredientQuantityExample => 'z. B. 500 g';

  @override
  String recipeRemoveIngredientNamed(String name) {
    return '$name entfernen';
  }

  @override
  String pantryStepDropped(String name) {
    return 'Deine Änderung an „$name“ wurde nicht bestätigt. Bitte prüfe den Bestand.';
  }

  @override
  String pantryStepUnclear(String name) {
    return 'Es ist unklar, ob deine Änderung an „$name“ übernommen wurde. Bitte prüfe den Bestand.';
  }

  @override
  String get smtpTestGreeting =>
      'Der Server wurde erreicht, hat aber keine Begrüßung gesendet. Prüfe, ob der Port zur Verschlüsselung passt.';

  @override
  String smtpTestStalled(String step) {
    return 'Der Server wurde erreicht, hat aber beim Schritt $step nicht mehr geantwortet oder die Verbindung geschlossen.';
  }
}
