# axTop Family starten, prüfen und bauen. Aufruf in diesem Ordner.

.PHONY: hilfe start emulator emulator-aus iphone iphone-start get gen format analyze test check bilder apk ios

SDK ?= $(HOME)/Library/Android/sdk

# Eigener Emulator auf eigenem Port, damit er neben dem einer anderen App
# laufen kann.
AVD ?= yuvomi-dev
PORT ?= 5560
# etwa  make emulator EMULATOR_OPTIONEN=-no-window
EMULATOR_OPTIONEN ?=

# Wohin `bilder` schreibt, etwa  make bilder BILDER=/tmp/vorher
BILDER ?= $(CURDIR)/build/bilder

# Gerät für `start`, etwa  make start GERAET=192.168.1.55:5555
# Die Namen zeigt  flutter devices
GERAET ?= emulator-$(PORT)

hilfe::
	@echo "make emulator      Emulator $(AVD) starten"
	@echo "make start         App starten (GERAET=…, Vorgabe $(GERAET))"
	@echo "make emulator-aus  Emulator beenden"
	@echo "make iphone        iPhone-Simulator starten (IPHONE=…)"
	@echo "make iphone-start  App im iPhone-Simulator starten"
	@echo "make check         Format, Analyse und alle Tests"
	@echo "make bilder        Die wichtigsten Seiten als Bilder (BILDER=…, Vorgabe $(BILDER))"
	@echo "make apk           APK zum Installieren ohne Play Store"
	@echo "make ios           App für iPhone und iPad ohne Signatur bauen"

# Trägt die App auf dem Gerät einen anderen Schlüssel (etwa aus dem Play
# Store), würde Flutter sie vorher deinstallieren, samt Eingaben, die noch
# nicht abgeglichen sind. Auf einem echten Gerät hält `start` deshalb an,
# wenn dort schon eine Fassung liegt, die kein Debug-Bau ist.
start:
	@case "$(GERAET)" in emulator-*) ;; *) \
	  if $(SDK)/platform-tools/adb -s "$(GERAET)" shell pm path app.axtop.family | grep -q package: && \
	     ! $(SDK)/platform-tools/adb -s "$(GERAET)" shell run-as app.axtop.family true 2>/dev/null; then \
	    echo "Auf $(GERAET) liegt schon axTop Family als fertige Fassung. Der Start würde sie samt nicht abgeglichenen Eingaben ersetzen."; \
	    echo "Erst in der App abgleichen und sie dann selbst deinstallieren."; exit 1; fi ;; esac
	flutter run -d $(GERAET)

emulator:
	@nohup $(SDK)/emulator/emulator -avd $(AVD) -port $(PORT) $(EMULATOR_OPTIONEN) >/dev/null 2>&1 &
	@$(SDK)/platform-tools/adb -s emulator-$(PORT) wait-for-device shell 'while [ "$$(getprop sys.boot_completed)" != 1 ]; do sleep 1; done'
	@echo "Emulator läuft als emulator-$(PORT)."

emulator-aus:
	$(SDK)/platform-tools/adb -s emulator-$(PORT) emu kill

IPHONE ?= iPhone 18 Pro

iphone:
	@xcrun simctl boot "$(IPHONE)" 2>/dev/null || true
	@open -a Simulator

iphone-start:
	flutter run -d "$(IPHONE)"

get:
	flutter pub get

# Erzeugten Code erneuern: Datenbank (lib/core/db/database.dart) und Texte
# (lib/l10n/*.arb)
gen:
	dart run build_runner build
	flutter gen-l10n

format:
	dart format lib test

analyze:
	dart format --output=none --set-exit-if-changed lib test
	flutter analyze

test:
	flutter test

check: analyze test

# Die wichtigsten Seiten mit einer Beispielfamilie als Bilder, hell und
# dunkel, ohne Emulator: um ein Aussehen vorher und nachher zu vergleichen.
bilder:
	FAMILY_SHOTS="$(BILDER)" flutter test test/screenshots_test.dart
	FAMILY_SHOTS="$(BILDER)" FAMILY_SHOTS_DARK=1 flutter test test/screenshots_test.dart

apk:
	flutter build apk --release

ios:
	flutter build ios --release --no-codesign
