# Home-App – Projektbrief

Gemeinsame Home-App für einen Zweipersonenhaushalt: Wetter der eigenen Station, Einkaufsliste, To-dos und Essensplan. Sie ersetzt die bisherige Flask-App auf dem Raspberry Pi.

Dieser Brief ist die verbindliche Grundlage für die Umsetzung. Weicht eine Anfrage davon ab, frage nach, statt ihn stillschweigend zu übergehen.

> Das Repo ist öffentlich. Keine IP-Adressen, ntfy-Themen, Schlüssel oder Passwörter in eingecheckte Dateien schreiben.

---

## 1. Arbeitsweise

- Kommunikation mit Jonas auf Deutsch (Schweizer Hochdeutsch, «ss» statt «ß»). Code, Bezeichner, Kommentare und Commit-Meldungen auf Englisch. Oberfläche auf Deutsch (de-CH).
- In kleinen Schritten arbeiten. Jede Phase endet in einem lauffähigen Zustand mit Commit (Conventional Commits).
- Vor folgenden Schritten nachfragen: Befehle auf dem Pi (per SSH), destruktive Datenbankoperationen, alles, was Geheimnisse betrifft, Änderungen an diesem Brief.
- Befehle, die auf dem Pi laufen, vor dem Ausführen kurz erklären.
- Datenbankänderungen nur als neue Migration (`supabase migration new`). Angewendete Migrationen nie nachträglich ändern.
- Auf das Produktivprojekt mit `supabase db push --remote` (die CLI zielt sonst auf die lokale DB). Nie `--include-seed`, nie `supabase config push`.
- Vor jedem `supabase db push --remote` ein Backup mit `supabase/backup.ps1` (Supabase Free macht keine Backups).
- Keine Funktionen ausserhalb des definierten Umfangs einbauen (Abschnitt 5). Ideen als Vorschlag notieren.

---

## 2. Architektur

```
iPhone A ─┐
          ├──► PWA (Svelte, GitHub Pages, HTTPS) ──► Supabase (EU)
iPhone B ─┘                                          Postgres · Auth · Realtime · pg_cron · pg_net
                                                       ▲                         │
                                     Upload alle 5 Min. │                         │ Aufgabe zugewiesen
                                                       │                         ▼
                              Pi Zero 2 + BME280 (station.py) ─────────────► ntfy.sh ──► iPhones
                                                  Wetter-Grenzwerte
```

| Komponente | Zuständig für | Nicht zuständig für |
|---|---|---|
| PWA | Anzeige, Erfassung, Offline-Lesen | Geheimnisse, Versand von Benachrichtigungen |
| Supabase | Daten, Login, Zugriffsschutz (RLS), Echtzeit-Sync, Verdichtung der Wetterdaten, Benachrichtigung bei Zuweisung | – |
| Pi | Messen, lokal zwischenspeichern, hochladen, Wetter-Grenzwerte prüfen | Webserver, Anzeige |
| ntfy.sh | Push-Nachrichten auf die iPhones | – |

---

## 3. Entscheide

| Nr. | Entscheid | Begründung |
|---|---|---|
| E1 | Frontend als PWA auf GitHub Pages | HTTPS ohne Aufwand (Service Worker möglich, kein Safari-HTTPS-Problem), entlastet den Pi |
| E2 | Backend Supabase, EU-Region (Irland, eu-west-1) | Postgres, Login und Echtzeit-Sync aus einer Hand; Daten nicht sensibel |
| E3 | Pi nur als Sensorknoten | App und Listen bleiben verfügbar, wenn der Pi offline ist (WLAN-Aussetzer, Solarbetrieb) |
| E4 | Svelte (aktuelle Hauptversion) + Vite + TypeScript, ohne SvelteKit | Gut lesbarer Code, kleine Bundles; statisches Hosting reicht |
| E5 | Navigation über Hash (`#/heute`, `#/einkauf` …) | GitHub Pages kennt kein Server-Routing |
| E6 | Diagramme mit uPlot | Schnell bei vielen Zeitreihenpunkten |
| E7 | Zwei persönliche Konten, Login per E-Mail-Einmalcode (OTP) | Nachvollziehbar, wer was erfasst hat und wem eine Aufgabe gehört. Magic Links öffnen sich auf iOS in Safari statt in der installierten App, deshalb Code statt Link |
| E8 | Offline nur lesen | Listen im Laden sichtbar, ohne Sync-Konflikte |
| E9 | Messung jede Minute, Upload alle 5 Minuten | Feine Auflösung bei wenig WLAN-Aktivität (Solarbetrieb) |
| E10 | Rohdaten 1 Jahr, danach nur Stunden- und Tagesmittel | Datenmenge bleibt bei grob 50 MB |
| E11 | Benachrichtigungen über ntfy | Läuft bereits; Web Push später nachrüstbar |
| E12 | Repo öffentlich | GitHub Pages gratis; Schutz über RLS, keine Geheimnisse im Repo |
| E13 | Entwicklung unter Windows 11 mit Docker Desktop (WSL2) | Rechner von Jonas; `supabase test db` braucht den lokalen Supabase-Stack |
| E14 | Stundenverdichtung nach Eingangszeit (`received_at`) | Nach einem WLAN-Ausfall nachgelieferte Werte (E3) werden ohne manuellen Eingriff verdichtet |
| E15 | Produktive Startdaten über ein Bootstrap-Skript ausserhalb des Repos | `seed.sql` läuft nur lokal; E-Mail-Adressen gehören nicht ins öffentliche Repo |
| E16 | Auth-Mails über eigenen SMTP-Dienst (Gmail mit App-Passwort) | Neue Gratis-Projekte können E-Mail-Vorlagen (Code statt Link, E7) nur mit eigenem SMTP ändern; der Standardversand stellt nur an Team-Mitglieder zu |

---

## 4. Funktionsumfang der ersten Version

### Heute (Startseite)
- Aktuelle Werte: Temperatur, Luftfeuchtigkeit, Luftdruck, Zeitpunkt der letzten Messung
- Ist die letzte Messung älter als 15 Minuten: Hinweis «Sensor antwortet nicht seit …», wenn sich die Station noch meldet, sonst «Station offline seit …» (nur Anzeige, keine Push-Nachricht)
- Heutiges Gericht aus dem Essensplan
- Fällige und überfällige To-dos der angemeldeten Person (inkl. «beide»)
- Anzahl offener Einkaufsartikel

### Klima
Der Sensor steht drinnen; in der Oberfläche heisst die Ansicht deshalb «Klima» (Route `#/klima`), im Code und in der Datenbank weiterhin `weather`.
- Aktuelle Werte wie auf «Heute»
- Zeiträume 1h, 24h, 7d, 30d, 1J
- Drei Diagramme: Temperatur, Luftfeuchtigkeit, Luftdruck

### Einkaufsliste
- Artikel erfassen: Name (Pflicht), Menge (Freitext, optional, z. B. «2 Pack», «500 g»), Kategorie (optional, sonst «Diverses»)
- Anzeige gruppiert nach Kategorie in Ladenreihenfolge (`sort_order`)
- Antippen hakt ab. Abgehakte Artikel bleiben durchgestrichen sichtbar bis «Erledigte entfernen»
- Einzelne Artikel bearbeiten und löschen
- Änderungen erscheinen auf dem anderen Gerät in Echtzeit
- Kategorien per Seed vorgegeben: Früchte & Gemüse, Brot & Backwaren, Milchprodukte & Eier, Fleisch & Fisch, Vorräte, Tiefkühl, Getränke, Haushalt & Drogerie, Tierbedarf, Diverses

### To-dos
- Erfassen: Titel (Pflicht), Notiz (optional), Fälligkeitsdatum (optional), Zuweisung: ich / andere Person / beide
- Sortierung: überfällig, heute, später, ohne Datum. Überfälliges hervorgehoben
- Filter «Meine» (mir oder beiden zugewiesen) und «Alle»
- Antippen klappt ein To-do auf und zeigt die ganze Notiz; Bearbeiten über eigene Schaltfläche
- Erinnerung per Push am Fälligkeitstag um 8 Uhr (§8)
- Erledigen, bearbeiten, löschen; Echtzeit-Sync

### Essensplan
- Wochenansicht Montag bis Sonntag, vor- und zurückblättern
- Pro Tag ein Gericht (Freitext), Antippen zum Bearbeiten
- Echtzeit-Sync

### Einstellungen
- Anzeigename, persönliches ntfy-Thema, Abmelden

---

## 5. Nicht im Umfang der ersten Version

Offline-Bearbeitung, Web Push, Push-Warnung «Station offline», wiederkehrende Aufgaben, mehrere Einkaufslisten, Artikelvorschläge, Rezeptsammlung, Verknüpfung Essensplan–Einkaufsliste, Kalender, Bearbeiten der Kategorien.

---

## 6. Datenmodell (Postgres)

Alle Zeitstempel als `timestamptz` in UTC, Anzeige in `Europe/Zurich`. Alle Haushaltsdaten tragen `household_id`.

| Tabelle | Wichtige Spalten | Bemerkung |
|---|---|---|
| `households` | `id`, `name` | Ein Datensatz |
| `profiles` | `id` (= `auth.users.id`), `household_id`, `display_name` | Haushaltsmitglieder |
| `notification_settings` | `user_id`, `ntfy_topic` | Nur die eigene Zeile lesbar |
| `shopping_categories` | `id`, `household_id`, `name`, `sort_order` | Angelegt durch `private.create_household()` |
| `shopping_items` | `id`, `household_id`, `name`, `quantity`, `category_id`, `is_done`, `done_at`, `done_by`, `created_by`, `created_at` | |
| `todos` | `id`, `household_id`, `title`, `notes`, `due_date`, `assigned_to` (NULL = beide), `is_done`, `done_at`, `done_by`, `created_by`, `created_at` | |
| `meal_plan` | `household_id`, `date`, `dish`, `updated_by`, `updated_at` | PK (`household_id`, `date`) |
| `stations` | `id`, `household_id`, `name`, `station_user_id`, `sensor_error_at` | Vorbereitet für weitere Stationen; `sensor_error_at` = letzte Meldung, dass der Sensor nicht antwortet |
| `measurements` | `station_id`, `measured_at`, `temperature`, `humidity`, `pressure`, `received_at` | PK (`station_id`, `measured_at`); `received_at` = Eingang in der DB |
| `measurements_hourly` | `station_id`, `hour`, `avg`/`min`/`max` je Grösse, `sample_count` | Per pg_cron befüllt |
| View `measurements_daily` | Tagesmittel aus `measurements_hourly` | |

### Startdaten
- Lokal: `supabase/seed.sql` legt Testpersonen, `station`, Haushalt, Kategorien, Station und synthetische Messwerte an.
- Produktiv: `supabase/bootstrap.example.sql` mit Platzhaltern für die drei Benutzer. Die ausgefüllte Kopie `supabase/bootstrap.sql` ist gitignored und wird einmal im SQL-Editor ausgeführt.
- Haushalt und Standardkategorien legt in beiden Fällen `private.create_household(name)` an.

### Zugriffsschutz (RLS auf allen Tabellen)
- Haushaltsmitglieder lesen und schreiben alle Daten ihres Haushalts. Eine Hilfsfunktion `current_household_id()` (security definer) verhindert rekursive Policies auf `profiles`.
- Der technische Benutzer `station` darf ausschliesslich in `measurements` einfügen und einen Sensorfehler melden (`report_sensor_error`), beides nur für die Station mit seiner `station_user_id`.
- `notification_settings`: nur die eigene Zeile.
- Registrierung deaktivieren, sobald die drei Benutzer angelegt sind (zwei Personen, `station`).
- Realtime für `shopping_items`, `todos` und `meal_plan` aktivieren.

---

## 7. Wetterdaten

### Erfassung auf dem Pi (`station/station.py`)
- BME280 an I2C-Adresse `0x77` (Bibliothek `adafruit-circuitpython-bme280`)
- Messung alle 60 s, Zwischenspeicher in lokaler SQLite-Tabelle
- Der Sensor wird für jede Messung neu eingerichtet, damit die Station einen Wackelkontakt ohne Neustart übersteht. Liefert er keine Werte, meldet sie das mit jedem Upload (`report_sensor_error`)
- Upload alle 5 Minuten als ein Batch über die RPC-Funktion `insert_measurements` (Duplikate werden ignoriert; ein direkter Upsert scheitert an der RLS, weil `station` nicht lesen darf). Nach Erfolg lokale Zeilen löschen, bei Fehler behalten und später erneut senden
- Erst messen, wenn die Uhr synchronisiert ist (der Pi hat keine Echtzeituhr; sonst trägt die erste Messung nach einem Neustart eine veraltete Zeit)
- Anmeldung als Benutzer `station` (E-Mail und Passwort aus `.env`). Kein Secret- oder Service-Role-Key auf dem Pi
- Wetter-Grenzwerte prüfen (Min/Max für Temperatur und Feuchtigkeit), Versand an das ntfy-Haushaltsthema. Pro Warnungsart eine Nachricht, wenn ein Wert die Grenze überschreitet; die nächste erst, wenn der Wert um die Hysterese (0,5 °C bzw. 2 %) in den Bereich zurückgekehrt ist und die Grenze danach erneut überschreitet. Aktive Warnungen überdauern Neustarts. Grenzwerte und Hysterese in `config.toml`, Thema in `.env`
- Betrieb als systemd-Dienst `home-station.service`, Logging ins Journal. Journal dauerhaft gespeichert, höchstens 50 MB
- WLAN-Watchdog (`station/wlan-watchdog.sh`, systemd-Timer alle 5 Minuten): Ist weder das Internet noch der Router erreichbar, startet er das WLAN über NetworkManager neu. Er ersetzt das frühere Skript, das nie eingeplant war und den nicht verwendeten Dienst `dhcpcd` neu startete

### Verdichtung (pg_cron)
- Stündlich: alle Stunden neu berechnen, in die in den letzten zwei Stunden Rohwerte eingetroffen sind (`received_at`), und in `measurements_hourly` schreiben (Upsert)
- Täglich: Rohwerte löschen, die älter als 1 Jahr sind
- Funktion `refresh_hourly(from, to)` für die Neuberechnung beliebiger Zeiträume (nach dem Legacy-Import)

### Abfrage
Die RPC-Funktion `get_weather_series(station_id, range)` liefert je Zeitraum die passende Auflösung:

| Zeitraum | Quelle | Punkte ca. |
|---|---|---|
| 1h | Rohdaten | 60 |
| 24h | Rohdaten | 1'440 |
| 7d | Stundenmittel | 168 |
| 30d | Stundenmittel | 720 |
| 1J | Tagesmittel | 365 |

---

## 8. Benachrichtigungen (ntfy)

- **Wetter-Grenzwerte:** vom Pi an ein gemeinsames Haushaltsthema.
- **Aufgabe zugewiesen:** Ein Datenbank-Trigger auf `todos` (INSERT und Änderung von `assigned_to`) sendet per `pg_net` an das ntfy-Thema der zugewiesenen Person. Bei «beide» geht die Nachricht an alle Mitglieder ausser der Person, die die Änderung vornimmt. Bei Selbstzuweisung keine Nachricht.
- **Fälligkeit:** Täglich um 8:00 Uhr Schweizer Zeit eine Sammelnachricht pro Person mit ihren offenen To-dos, die heute fällig sind (ihr zugewiesen oder «beide»), an ihr persönliches Thema; per pg_cron und `pg_net`. Überfällige To-dos werden nicht erneut gemeldet.
- Alle Themen neu und zufällig wählen (mindestens 20 Zeichen). Wer ein Thema kennt, kann mitlesen.

---

## 9. Sicherheit und Geheimnisse

- Im Frontend nur Supabase-URL und öffentlicher Schlüssel (publishable bzw. anon key). Beides ist für öffentliche Clients vorgesehen, geschützt wird über RLS.
- Der Secret- bzw. Service-Role-Key wird weder im Repo noch auf dem Pi verwendet.
- `.env`, `station/config.toml`, `supabase/bootstrap.sql` und lokale Datenbanken stehen in `.gitignore`. Im Repo liegen nur `*.example`-Dateien. `supabase/config.toml` (lokale CLI-Konfiguration ohne Geheimnisse) ist versioniert.
- RLS-Policies mit Tests absichern (`supabase test db`): Ein fremder Benutzer sieht nichts, `station` darf nur Messwerte einfügen und Sensorfehler melden.

---

## 10. Nichtfunktionale Anforderungen

- Start der installierten App bis zur Anzeige zwischengespeicherter Daten unter 1 Sekunde
- Keine Abfrage liefert mehr als ca. 1'500 Punkte an das Frontend
- Offline: App-Hülle per Service Worker (`vite-plugin-pwa`), letzte Listenstände in IndexedDB. Bearbeitung gesperrt, mit sichtbarem Offline-Hinweis
- Für iPhone optimiert (Safe Areas, Dark Mode nach Systemeinstellung). Datums- und Zahlenformate de-CH, Woche beginnt am Montag
- App-Icon und Manifest für «Zum Home-Bildschirm»

---

## 11. Repo-Struktur

```
home-app/
├── CLAUDE.md
├── README.md
├── .gitattributes                 # LF-Zeilenenden (Entwicklung unter Windows)
├── .github/workflows/deploy.yml   # Build und Deployment auf GitHub Pages
├── web/                           # Svelte-PWA
│   ├── src/
│   │   ├── lib/                   # Supabase-Client, Stores, Hilfsfunktionen
│   │   ├── views/                 # Today, Weather, Shopping, Todos, Meals, Settings
│   │   └── components/
│   ├── public/                    # Icons
│   └── .env.example               # VITE_SUPABASE_URL, VITE_SUPABASE_PUBLISHABLE_KEY
├── station/                       # Python für den Pi
│   ├── station.py
│   ├── import_legacy.py
│   ├── config.example.toml
│   ├── .env.example
│   └── home-station.service
└── supabase/
    ├── config.toml
    ├── migrations/
    ├── seed.sql
    ├── bootstrap.example.sql
    └── tests/
```

GitHub Pages: Vite-`base` auf `/<repo-name>/` setzen. Supabase-URL und öffentlichen Schlüssel als GitHub-Actions-Variablen hinterlegen.

---

## 12. Umsetzungsphasen

0. **Vorbereitung (Jonas):** GitHub-Repo, Supabase-Projekt in der EU-Region, drei Benutzer anlegen. Entwicklung unter Windows 11 mit Node.js LTS, Supabase CLI (Scoop) und Docker Desktop (WSL2).
1. **Datenbank:** Schema, RLS, Seed, pg_cron-Jobs, RPC-Funktionen, RLS-Tests. Abschluss: Migrationen auf das Produktivprojekt anwenden (`supabase db push`) und Bootstrap ausführen (beides Jonas).
2. **Legacy-Import:** `station/import_legacy.py` überträgt `~/wetterstation/messwerte.db` idempotent. Die alten Zeitstempel sind naive Ortszeit: vorher die Zeitzone des Pi prüfen (`timedatectl`) und für die Umrechnung nach UTC verwenden. Danach `refresh_hourly` für den ganzen Zeitraum. Die alte App läuft weiter.
3. **Frontend:** Login, Einkauf, To-dos, Essensplan, Wetter, Heute, Einstellungen.
4. **PWA und Deployment:** Service Worker, Manifest, GitHub Actions auf Pages. Installation auf beiden iPhones.
5. **Umstellung der Station:** `wetterstation.service` stoppen und deaktivieren, `home-station.service` starten, Legacy-Import erneut ausführen, mit `--since` ab dem Tag des ersten Imports (schliesst die Lücke). Der Sensor wird nie von zwei Prozessen gleichzeitig gelesen.
6. **Benachrichtigung bei Zuweisung:** Trigger mit `pg_net`.
7. **Abschluss:** alte Flask-App und nicht mehr benötigte Pakete entfernen, Wetterstation-Guide aktualisieren.

---

## 13. Vor dem Start prüfen

- Aktuelle Bedingungen der Gratis-Pläne von Supabase (Datenbankgrösse, Pausieren inaktiver Projekte) und GitHub Pages
- Region des Supabase-Projekts beim Anlegen wählen; sie lässt sich nachträglich nicht ändern
- E-Mail-Vorlage «Magic Link» auf Einmalcode (`{{ .Token }}`) statt Link umstellen. Dafür ist ein eigener SMTP-Dienst nötig (E16); Zugangsdaten stehen nur im Supabase-Dashboard
