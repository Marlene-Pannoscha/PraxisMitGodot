# Vergleich der bisherigen und neuen Personalverteilung

Historischer Messstand vor der konkreten Matrix S1–S3/R1/A1–A2 und der ausdrücklichen
Rollenpriorität. Die neueren Ergebnisse stehen in [Ergebnis-Matrix.md](Ergebnis-Matrix.md).

Gemessen am 01.12.2026 mit dem aus Godot geladenen Offline-Grundriss,
Zufallsstartwert 42, 480 Minuten Öffnungszeit und anschließendem Nachlauf.
Der bisherige Ablauf ist der im aktuellen Kern erhaltene Ausführungspfad ohne
PersonalEinsatzplan; der neue Ablauf verwendet den gemeinsamen Rollenpool.
Es wurde kein historischer Commit ausgecheckt.

## Aktuelle Besetzung: vier Personen

Eine Rezeptionistin, eine Schwester und zwei Ärzte. Keine dieser vier Personen
hat mehrere Qualifikationen. In dieser Besetzung findet daher kein Rollenwechsel statt.

| Kennzahl | Bisher | Neu | Differenz neu minus bisher |
|---|---:|---:|---:|
| Eingetretene Patienten | 71 | 71 | 0 |
| Abgeschlossene Arztbehandlungen | 71 | 71 | 0 |
| Abgebrochene Patienten laut Kernzähler | 0 | 0 | 0 |
| Mittlere erfasste Wartezeit Rezeption | 3,12 min | 4,69 min | +1,58 min |
| Mittlere erfasste Wartezeit Schwester | 3,91 min | 3,67 min | −0,24 min |
| Mittlere erfasste Wartezeit Arzt | 12,15 min | 11,45 min | −0,70 min |
| Mittlere Gesamtprozesszeit | 32,28 min | 34,00 min | +1,72 min |
| Behandlungsauslastung des gesamten Teams | 46,81 % | 46,81 % | 0,00 Prozentpunkte |

## Zusätzlicher Versuch: fünf Personen, davon eine flexibel

Dieselben vier Personen plus die vorhandene Vorlage schwester_2. Im bisherigen
Ablauf arbeitet diese zusätzliche Person gemäß ihrer gespeicherten Einsatzrolle
fest an der Rezeption: zwei Rezeption, eine Schwester, zwei Ärzte.
Im neuen Ablauf darf dieselbe Person Rezeption und Schwester übernehmen.
Die Stammrollen-Zählung ist dann eine Rezeption, zwei Schwestern, zwei Ärzte;
das sind keine gleichzeitig garantierten Kapazitäten. In beiden Varianten sind
genau dieselben fünf Personen eingestellt. Die aktuelle Nutzerbesetzung wurde nicht gespeichert oder verändert.

| Kennzahl | Bisher, feste Rollen | Neu, flexible Rollen | Differenz neu minus bisher |
|---|---:|---:|---:|
| Eingetretene Patienten | 71 | 71 | 0 |
| Abgeschlossene Arztbehandlungen | 71 | 71 | 0 |
| Abgebrochene Patienten laut Kernzähler | 0 | 0 | 0 |
| Mittlere erfasste Wartezeit Rezeption | 0,14 min | 0,79 min | +0,66 min |
| Mittlere erfasste Wartezeit Schwester | 3,07 min | 0,90 min | −2,17 min |
| Mittlere erfasste Wartezeit Arzt | 12,69 min | 13,04 min | +0,35 min |
| Mittlere Gesamtprozesszeit | 27,62 min | 27,93 min | +0,31 min |
| Behandlungsauslastung des gesamten Teams | 37,45 % | 37,45 % | 0,00 Prozentpunkte |

Die Ereignisse bestätigen, dass schwester_2 im neuen Tageslauf beide Rollen ausübt.
Geringere Wartezeit bei einer Station bedeutet nicht automatisch kürzere
Gesamtprozesszeit: Der Patientenstrom zu den folgenden Stationen verändert sich.

## Bedeutung und Grenzen

- Ein Simulationstag mit einem Startwert, keine statistische Aussage über viele Tage.
- Die Patienten-IDs und Eintrittszeitpunkte wurden zwischen den Varianten verglichen und stimmen exakt überein.
- Wartezeiten und Gesamtprozesszeit stammen direkt aus den bestehenden Kernkennzahlen.
  Die Wartezeiten umfassen je nach Phase auch Wege-/Wartezimmeranteile bis zum
  Behandlungsbeginn. Rezeption wird pro Besuch gemittelt, einschließlich Rückbesuchen.
  Die drei Stationsmittelwerte lassen sich daher nicht einfach zur Aufenthaltszeit addieren.
- Behandlungsauslastung bedeutet: Summe der tatsächlichen Behandlungsintervalle,
  auf die Öffnungszeit begrenzt, geteilt durch Personenanzahl mal 480 Minuten.
  Wege und Reservierungen sind darin nicht enthalten; diese Zahl ist keine vollständige
  Messung der gebundenen Personalzeit und keine Auslastung pro Rolle.
- Alle Patienten werden in beiden Varianten behandelt; entsprechend bleibt die
  gesamte geleistete Behandlungsarbeit bei gleicher Besetzung unverändert.
- Verglichen wird die gesamte Ablaufsänderung. Neben Rollenpool und zufälliger
  Arbeitsplatzwahl berücksichtigt der neue Ablauf Personalwege und eine zusätzliche
  Patientenbewegung zum Rezeptionsplatz (10 Sekunden je Besuch). Die Differenzen
  können deshalb nicht allein dem Rollenwechsel zugeschrieben werden.
- Die bestehende Prognoseberechnung verwendet weiterhin getrennte Rollenkapazitäten.
  Auch diese Näherung gehört zum gemessenen aktuellen Verhalten.

## Wiederholen

Aus dem Repository-Hauptverzeichnis den Godot-Export ausführen:

```powershell
& 'C:/Tools/Godot_v4.7.2-stable_mono_win64/Godot_v4.7.2-stable_mono_win64_console.exe' --headless --path Praxis.Visualisierung --script res://tests/personalvergleich_export.gd -- C:/home/PraxisMitGodot/Tests/Personalvergleich/Plan.json
dotnet run --project Tests/Personalvergleich/Personalvergleich.csproj -- Tests/Personalvergleich/Plan.json Tests/Personalvergleich/Messwerte.json
```

Der Export liest den aktuell geladenen Godot-Grundriss. Eine spätere Änderung
der lokalen Konfiguration kann deshalb andere Ergebnisse liefern. Der für diesen
Bericht verwendete [Plan](Plan.json) und die [ungekürzten Messwerte](Messwerte.json)
liegen neben diesem Bericht. Der Vergleich schreibt keine Simulationskonfiguration.
