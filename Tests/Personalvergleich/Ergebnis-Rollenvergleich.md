# Neuer Simulationsablauf: mit und ohne Rollenwechsel

**Historischer Messstand vor Einführung der Stammrollen-Bevorzugung.** Die Zahlen
bleiben als Vergleich erhalten. Ein erneuter Lauf mit dem heutigen Code verwendet
die neue Personenauswahl und kann deshalb andere Ergebnisse liefern.

Ausgeführt am 01.12.2026. Beide Varianten verwenden den aktuellen gemeinsamen
Personalpool, dieselbe Rollenpriorität, Arbeitsplatzwahl und Wegelogik.
Ohne Rollenwechsel wird jede Person auf ihre Stammrolle beschränkt.
Mit Rollenwechsel gelten die konfigurierten individuellen Fähigkeiten.
Damit unterscheidet sich dieser Vergleich von den älteren Vergleichen mit dem Legacy-Ablauf.

## Standardbesetzung: vier Personen

R1 (Rezeption/Schwester), S1 (Schwester/Rezeption), A1 (Arzt/Schwester), A2 (Arzt).
S2 und S3 sind nicht eingestellt. Grundriss und Anfangsarbeitsplätze wurden aus
dem aktuellen Godot-Offline-Layout exportiert. Öffnungszeit 480 Minuten, Seed 42.

| Kennzahl | Ohne Rollenwechsel | Mit Rollenwechsel |
|---|---:|---:|
| Eingetretene Patienten | 71 | 71 |
| Abgeschlossene Arztbehandlungen | 71 | 71 |
| Abgebrochene Patienten laut Kernzähler | 0 | 0 |
| Mittlere Wartezeit Rezeption | 4,69 min | 2,41 min |
| Mittlere Wartezeit Schwester | 3,67 min | 1,89 min |
| Mittlere Wartezeit Arzt | 11,45 min | 11,37 min |
| Mittlere Gesamtprozesszeit | 34,00 min | 29,36 min |
| Längste Wartezeit Rezeption | 17,68 min | 15,04 min |
| Längste Wartezeit Schwester | 23,53 min | 12,63 min |
| Längste Wartezeit Arzt | 59,72 min | 76,25 min |
| Längste Gesamtprozesszeit | 93,62 min | 114,34 min |
| Behandlungsauslastung gesamtes Team | 46,81 % | 46,81 % |

| Person | Behandlungsauslastung ohne Rollenwechsel | Mit Rollenwechsel |
|---|---:|---:|
| R1 | 43,28 % | 35,71 % |
| S1 | 38,09 % | 38,24 % |
| A1 | 53,50 % | 54,57 % |
| A2 | 52,38 % | 58,73 % |

R1, S1 und A1 übernehmen im zweiten Lauf tatsächlich Aufgaben in mehreren Rollen.
Die mittlere Gesamtprozesszeit sinkt um 4,64 Minuten, während sich das Maximum
erhöht. Eine kürzere mittlere Wartezeit bedeutet daher keine Verbesserung für jeden Patienten.

## Zusatzversuch mit S2: fünf Personen

| Kennzahl | Ohne Rollenwechsel | Mit Rollenwechsel |
|---|---:|---:|
| Mittlere Wartezeit Rezeption | 4,33 min | 0,70 min |
| Mittlere Wartezeit Schwester | 0,52 min | 0,74 min |
| Mittlere Wartezeit Arzt | 11,89 min | 13,24 min |
| Mittlere Gesamtprozesszeit | 32,27 min | 27,89 min |
| Längste Gesamtprozesszeit | 91,20 min | 114,39 min |
| Behandlungsauslastung gesamtes Team | 37,45 % | 37,45 % |
| Abgeschlossene Arztbehandlungen | 71 | 71 |

## Definitionen und Reproduzierbarkeit

- Alle Warte- und Gesamtprozessmittelwerte stammen aus den vorhandenen Kernkennzahlen.
  Je nach Phase enthalten sie auch Wege-/Wartezimmeranteile bis zum Behandlungsbeginn.
  Rezeption wird pro Besuch einschließlich Rückbesuchen gemittelt.
- Behandlungsauslastung pro Person: Summe der tatsächlichen Behandlungsintervalle
  dieser Personal-ID innerhalb der 480 Minuten Öffnungszeit, geteilt durch 480.
  Wege und reserviertes Warten sind nicht enthalten. Die Teamauslastung ist der
  Mittelwert dieser vier bzw. fünf Personenwerte. Diese Auswertung wurde aus den
  Simulationsereignissen berechnet; eine neue Kennzahlenanzeige in Godot wurde nicht eingebaut.
- Die Summe der personenbezogenen Behandlungszeiten wird vom Vergleichsprogramm
  gegen die gesamte Behandlungszeit geprüft. Alle begonnenen Behandlungen sind
  zum Ende des simulierten Nachlaufs abgeschlossen.
- Patienten-IDs und Eintrittszeitpunkte stimmen zwischen den Varianten exakt überein;
  das Vergleichsprogramm bricht bei Abweichung ab.
- Ein Tag mit einem Startwert, keine statistische Aussage über viele Läufe.
  Die bestehende Prognoseberechnung mit getrennten Rollenkapazitäten bleibt aktiv.
- Der Vergleich verändert keine gespeicherte Nutzerbesetzung und keine Simulationskonfiguration.

Eingaben: [Plan-Rollenvergleich.json](Plan-Rollenvergleich.json).
Vollständige Messwerte: [Messwerte-Rollenvergleich.json](Messwerte-Rollenvergleich.json).

Wiederholen aus dem Repository-Hauptverzeichnis:

```powershell
dotnet run --project Tests/Personalvergleich/Personalvergleich.csproj --no-restore -- Tests/Personalvergleich/Plan-Rollenvergleich.json Tests/Personalvergleich/Messwerte-Rollenvergleich.json --rollenvergleich
```
