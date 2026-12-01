# Personal-Matrix und Rollenpriorität: Messung vom 01.12.2026

Historischer Messstand vor der später ergänzten Stammrollen-Bevorzugung.
Die folgenden Messergebnisse und die beschriebene Auswahlregel beziehen sich auf diesen Stand.

Umgesetzt ist exakt diese Vorlagenliste:

| ID | Stammrolle | Erlaubte Rollen |
|---|---|---|
| S1 | Schwester | Schwester, Rezeption |
| S2 | Schwester | Schwester |
| S3 | Schwester | Schwester, Rezeption |
| R1 | Rezeption | Rezeption, Schwester |
| A1 | Arzt | Arzt, Schwester |
| A2 | Arzt | Arzt |

Der Pool wählt unter aktuell ausführbaren wartenden Aufgaben zuerst Arzt,
dann Schwester, dann Rezeption. Innerhalb derselben Rolle folgen Patientenpriorität
und Eingangsreihenfolge. Die Person mit weniger Fähigkeiten wird bevorzugt;
bei Gleichstand bleibt die FIFO-Reihenfolge der freien Personen erhalten.
Die Auswahl verwendet Fähigkeiten, keine Sonderbehandlung bestimmter IDs.
Bereits reservierte Aufgaben und Wege werden nicht unterbrochen. Eine nicht
ausführbare Arztaufgabe blockiert andere passende freie Personen/Arbeitsplätze nicht.

## Vier eingestellte Personen: vorheriger Rollenpool gegen neue Matrix/Regel

Gleicher exportierter Godot-Grundriss und dieselben Startplätze, 480 Minuten
Öffnungszeit, Seed 42. Die Personal-IDs der alten Standardvorlagen wurden migriert.
Vorher: rezeption_1, schwester_1, arzt_1, arzt_2 jeweils mit nur einer Fähigkeit.
Jetzt: R1, S1, A1, A2 gemäß Matrix. S2 und S3 sind in diesem Versuch nicht eingestellt.

| Kennzahl | Vorheriger Rollenpool | Neue Matrix und Priorität | Differenz |
|---|---:|---:|---:|
| Patienten eingetreten | 71 | 71 | 0 |
| Arztbehandlungen abgeschlossen | 71 | 71 | 0 |
| Abgebrochene Patienten laut Kernzähler | 0 | 0 | 0 |
| Ø erfasste Wartezeit Rezeption | 4,69 min | 2,41 min | −2,29 min |
| Ø erfasste Wartezeit Schwester | 3,67 min | 1,89 min | −1,77 min |
| Ø erfasste Wartezeit Arzt | 11,45 min | 11,37 min | −0,08 min |
| Ø Gesamtprozesszeit | 34,00 min | 29,36 min | −4,64 min |
| Behandlungsauslastung gesamtes Team | 46,81 % | 46,81 % | 0,00 Prozentpunkte |

Die Ereignisse belegen Aufgaben in mehreren Rollen für R1, S1 und A1.
A2 bleibt ausschließlich in der Arztrolle. Die Differenzen beschreiben die
gemeinsame Änderung von Fähigkeiten, Aufgabenreihenfolge und Personenauswahl;
der isolierte Einfluss jeder einzelnen Änderung wurde nicht gemessen.

## Fünf eingestellte Personen: gleiche neue Matrix, feste gegen flexible Aufgaben

Zusätzlich wird S2 eingestellt. Beide Varianten haben R1, S1, S2, A1 und A2.
Die feste Variante nutzt nur die Stammrollen (1 Rezeption, 2 Schwester, 2 Arzt).
S3 bleibt eine nicht eingestellte Vorlage.

| Kennzahl | Feste Rollen, bisheriger Ablauf | Rollenpool mit neuer Matrix |
|---|---:|---:|
| Ø erfasste Wartezeit Rezeption | 3,50 min | 0,70 min |
| Ø erfasste Wartezeit Schwester | 0,76 min | 0,74 min |
| Ø erfasste Wartezeit Arzt | 11,81 min | 13,24 min |
| Ø Gesamtprozesszeit | 30,97 min | 27,89 min |
| Behandlungsauslastung gesamtes Team | 37,45 % | 37,45 % |
| Abgeschlossene Arztbehandlungen | 71 | 71 |
| Abgebrochene Patienten | 0 | 0 |

## Methode und Grenzen

- Ein Simulationstag, keine statistische Aussage über viele Zufallsstartwerte.
- Patienteneintrittszeitpunkte und IDs stimmen zwischen fester und flexibler Variante
  exakt überein. Historischer und aktueller Export enthalten denselben Grundriss,
  dieselben Wege und dieselben Startarbeitsplätze für die vier Personen (mit neuen IDs).
- Vorher-Werte stammen aus [Messwerte.json](Messwerte.json), jeweils Variante
  „Neu: gemeinsamer Rollenpool“. Neue Werte stehen in [Messwerte-Matrix.json](Messwerte-Matrix.json).
- Die Wartezeiten sind die vorhandenen Kernkennzahlen, je nach Phase einschließlich
  Wege-/Wartezimmeranteilen. Rezeptionsbesuche werden einzeln gemittelt.
- Behandlungsauslastung: Behandlungszeit innerhalb der Öffnungszeit geteilt durch
  Personenanzahl mal 480 Minuten. Wege und Reservierungen sind darin nicht enthalten.
- Die unveränderte Prognose verwendet weiterhin getrennte Rollenkapazitäten.
- Die fünf-Personen-Tabelle vergleicht den gesamten bisherigen festen Ablauf gegen
  den neuen Ablauf; letzterer enthält auch die zusätzliche Patientenbewegung
  zum Rezeptionsplatz (10 Sekunden pro Besuch).
- Die gespeicherte Personalanzahl und das Nutzerlayout wurden nicht verändert.

Für die Wiederholung [Plan-Matrix.json](Plan-Matrix.json) statt Plan.json und
Messwerte-Matrix.json statt Messwerte.json mit den Befehlen aus
[Ergebnis.md](Ergebnis.md) verwenden. Der historische Bericht bleibt erhalten.

Geprüft sind die exakte Matrix, Arztvorrang bei wartenden Aufgaben,
Patientenpriorität/FIFO, Spezialistenwahl, fehlende Doppelreservierungen,
erneute Zuweisung bei Freigabe und komplette deterministische Tagesläufe.
