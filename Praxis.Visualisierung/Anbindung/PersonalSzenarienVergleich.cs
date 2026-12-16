using System.Text.Json;
using System.Text.Json.Nodes;
using simSharpSimulation;

namespace Praxis.Visualisierung.Anbindung;

/// <summary>
/// Erstellt Personalszenarien auf einem bereits vorbereiteten Grundriss und berechnet
/// deren Ergebnisse ohne und mit Rollenwechsel mithilfe der bestehenden Simulation.
/// Räume, Arbeitsplätze und Wege werden aus der Eingabe übernommen, nicht neu erzeugt.
/// </summary>
/// <remarks>
/// Ablauf: Eingabe lesen → mögliche Personaländerungen bilden → je Szenario zwei Läufe
/// ausführen → Ereignisse und Simulationsstatistiken auswerten → Ergebnis als JSON liefern.
/// Die Klasse zeichnet keine Diagramme. Sie liefert die Daten für die Godot-Auswertung
/// und kann auch vom Kommandozeilenprogramm für Personalvergleiche verwendet werden.
/// Ein einzelner Arbeitstag mit einem Seed ist ein konkreter Vergleichslauf und liefert
/// weder Konfidenzintervalle noch einen Nachweis einer allgemeinen Auslastungsgrenze.
/// </remarks>
public static class PersonalSzenarienVergleich
{
    // Feste Reihenfolge für Szenarien, Personalzahlen und Raumangaben im Ergebnis.
    private static readonly string[] Rollen = ["Rezeption", "Schwester", "Arzt"];

    /// <summary>
    /// Erzeugt nur die Szenarienvorschau. Es werden weder Simulationen gestartet noch
    /// globale Simulationseinstellungen verändert. Die Oberfläche kann damit vorab
    /// zulässige Optionen und Gründe für ausgeschlossene Personalzugänge anzeigen.
    /// </summary>
    /// <param name="json">Plan mit arbeitsplaetze sowie personen/starts oder szenarien[0].</param>
    /// <returns>JSON mit den Feldern szenarien und ausgeschlossen.</returns>
    public static string Optionen(string json)
    {
        using var doc = JsonDocument.Parse(json);
        return JsonSerializer.Serialize(ErstelleSzenarien(doc.RootElement));
    }

    private static object ErstelleSzenarien(JsonElement root)
    {
        // Zwei Eingabeformen sind möglich: der aktuelle Plan direkt an der Wurzel oder
        // eine ältere Plandatei mit Szenarienliste. In letzterem Fall ist das erste
        // Szenario die Ausgangsbesetzung für die automatisch abgeleiteten Vergleiche.
        var basis = root.TryGetProperty("szenarien", out var alt) ? alt[0] : root;
        var personen = basis.GetProperty("personen").EnumerateArray().ToArray();
        var starts = basis.GetProperty("starts").EnumerateArray().ToArray();
        var plaetze = root.GetProperty("arbeitsplaetze").EnumerateArray().ToArray();
        // "Belegt" bedeutet hier: einer Person als Startplatz zugeordnet. Dies ist
        // eine Prüfung der Ausgangskonfiguration, keine Messung der momentanen Belegung
        // während eines Laufs. Die tatsächliche Reservierung übernimmt der Personalpool.
        var belegtePlaetze = starts.Select(p => S(p, "arbeitsplatz_id")).ToHashSet();
        var belegteRaeume = plaetze.Where(p => belegtePlaetze.Contains(S(p, "id"))).Select(p => S(p, "raum_id")).ToHashSet();
        var szenarien = new List<JsonObject>();
        var ausgeschlossen = new List<string>();
        // Jede Variante erhält unabhängige Kopien von Personen und Startzuordnungen.
        // Dadurch verändern Zugang oder Abgang weder die Eingabe noch andere Varianten.
        // Grundriss und Wege liegen weiterhin gemeinsam auf der Wurzelebene des Plans.
        JsonObject Kopie(string name) => new() { ["name"] = name,
            ["personen"] = JsonNode.Parse(basis.GetProperty("personen").GetRawText()),
            ["starts"] = JsonNode.Parse(basis.GetProperty("starts").GetRawText()) };
        szenarien.Add(Kopie("Ausgangsbesetzung dieses Laufs"));
        foreach (string rolle in Rollen)
        {
            // Pro Rolle wird höchstens eine Zugangsvariante erzeugt. Ein freier Platz
            // genügt an der Rezeption. Für Arzt/Schwester muss zusätzlich der gesamte
            // zugehörige Raum frei von Startzuordnungen sein: Ein zweiter Schreibtisch
            // im bereits zugeordneten Behandlungsraum ermöglicht keinen Personalzugang.
            var platz = plaetze.FirstOrDefault(p => S(p, "qualifikation") == rolle && !belegtePlaetze.Contains(S(p, "id")) &&
                (rolle == "Rezeption" || !belegteRaeume.Contains(S(p, "raum_id"))));
            string titel = rolle switch { "Arzt" => "Ein weiterer Arzt", "Schwester" => "Eine weitere Schwester", _ => "Eine weitere Rezeption" };
            if (platz.ValueKind == JsonValueKind.Undefined)
                ausgeschlossen.Add(titel + ": zuerst einen freien geeigneten " + (rolle == "Rezeption" ? "Arbeitsplatz" : "Raum") + " im Baumodus vorbereiten.");
            else
            {
                // Erste noch unbenutzte Kennung wählen, z. B. A3. Vorhandene Personen
                // behalten ihre IDs. Die zusätzliche Person erhält ausschließlich die
                // neue Stammrolle als Qualifikation; sie ist nicht automatisch mehrfach qualifiziert.
                string praefix = rolle[..1];
                int nummer = 1;
                while (personen.Any(p => S(p, "id") == praefix + nummer)) nummer++;
                string id = praefix + nummer;
                var zugang = Kopie(titel + " (" + id + ")");
                zugang["personen"]!.AsArray().Add(new JsonObject { ["id"] = id, ["stammrolle"] = rolle,
                    ["einsatzrolle"] = rolle, ["qualifikationen"] = new JsonArray(JsonValue.Create(rolle)) });
                zugang["starts"]!.AsArray().Add(new JsonObject { ["personal_id"] = id, ["arbeitsplatz_id"] = S(platz, "id") });
                zugang["hinweis"] = "Personalzugang: " + id + " ist nur fuer " + rolle + " qualifiziert. Startplatz: " + S(platz, "id") + ". Der vorbereitete Grundriss bleibt erhalten.";
                szenarien.Add(zugang);
            }
        }
        // Je Stammrolle entsteht höchstens eine Abgangsvariante. Entfernt wird die letzte
        // passende Person in der Eingabereihenfolge, nicht zwingend die höchste ID.
        // Jede Variante geht wieder von der Basis aus: Änderungen werden nicht kombiniert.
        // Mindestens eine Person insgesamt bleibt übrig; eine einzelne Rolle darf entfallen.
        // Entfernt werden nur Person und Startzuordnung, nicht deren Raum oder Arbeitsplatz.
        foreach (string rolle in Rollen)
        {
            var person = personen.LastOrDefault(p => S(p, "stammrolle") == rolle);
            if (person.ValueKind == JsonValueKind.Undefined || personen.Length <= 1) continue;
            string id = S(person, "id");
            string titel = rolle switch { "Arzt" => "Ein Arzt weniger", "Schwester" => "Eine Schwester weniger", _ => "Eine Rezeption weniger" };
            var abgang = Kopie(titel + " (" + id + " entfaellt)");
            var liste = abgang["personen"]!.AsArray();
            liste.Remove(liste.Single(p => p!["id"]!.GetValue<string>() == id));
            var anfang = abgang["starts"]!.AsArray();
            anfang.Remove(anfang.Single(p => p!["personal_id"]!.GetValue<string>() == id));
            abgang["hinweis"] = "Personalabgang: " + id + ". Alle vorbereiteten Raeume bleiben erhalten. Ohne Rollenwechsel koennen Aufgaben einer vollstaendig fehlenden Rolle nicht bedient werden. Mittelwerte nur fuer tatsaechlich bediente Faelle interpretieren.";
            szenarien.Add(abgang);
        }
        return new { szenarien, ausgeschlossen };
    }

    /// <summary>
    /// Führt die Vergleichsläufe aus und liefert deren Kennzahlen als lesbares JSON.
    /// Warte- und Aufenthaltszeiten sind Minuten; Auslastungen sind Prozentwerte.
    /// </summary>
    /// <param name="json">Plan einschließlich Arbeitsplätzen, Wegen, Personal und Startzuordnungen.</param>
    /// <param name="rollenvergleich">
    /// true: automatisch abgeleitete Szenarien jeweils ohne/mit Rollenwechsel ausführen.
    /// false: die explizite Szenarienliste der Eingabe als bisherigen Ablauf ohne Personalplan
    /// gegen den neuen Ablauf mit Personalplan vergleichen (Bezeichnungen Bisher/Neu).
    /// </param>
    /// <remarks>
    /// Diese Methode verändert statische Einstellungen von OriginalSimulation und ist
    /// nicht für parallele Aufrufe im selben Prozess ausgelegt. Die Oberfläche führt sie
    /// in einem eigenen Godot-Prozess aus. Erst diese Prozessgrenze schützt den Live-Lauf;
    /// die Methode selbst stellt die vorherigen globalen Einstellungen nicht wieder her.
    /// Fehler werden hier weitergegeben; die Godot-Bridge übersetzt sie in Fehler-JSON.
    /// </remarks>
    public static string Berechnen(string json, bool rollenvergleich = true)
    {
        using var doc = JsonDocument.Parse(json);
        var root = doc.RootElement;
        // JSON-Geometriedaten in die vorhandenen Typen des Simulationskerns übersetzen.
        // Die Punkte eines Wegs werden unverändert übernommen. Die tatsächliche
        // Personalbewegung berechnet der Kern anhand dieses Plans.
        var plaetze = root.GetProperty("arbeitsplaetze").EnumerateArray().Select(p => new PersonalArbeitsplatz(
            S(p, "id"), S(p, "qualifikation"), S(p, "raum_id"), p.GetProperty("position")[0].GetDouble(), p.GetProperty("position")[1].GetDouble())).ToArray();
        var wege = root.GetProperty("wege").EnumerateArray().Select(w => new PersonalWeg(S(w, "von"), S(w, "nach"),
            w.GetProperty("punkte").EnumerateArray().Select(p => new PersonalWegpunkt(p[0].GetDouble(), p[1].GetDouble())).ToArray())).ToArray();
        using var optionen = JsonDocument.Parse(Optionen(json));
        var szenarien = rollenvergleich ? optionen.RootElement.GetProperty("szenarien") : root.GetProperty("szenarien");
        // Standard: ein Arbeitstag mit acht Stunden Öffnungszeit. Der Simulationskern
        // darf anschließend einen Nachlauf ausführen, um begonnene Behandlungen zu beenden.
        double dauer = root.TryGetProperty("oeffnungsdauerMinuten", out var dauerJson) ? dauerJson.GetDouble() : 480;
        var resultate = new List<object>();
        foreach (var szenario in szenarien.EnumerateArray())
        {
            // Person enthält ID, Stammrolle und Qualifikationen. starts legt den
            // räumlichen Ausgangspunkt fest. Derselbe vorbereitete Grundriss wird in
            // beiden Varianten genutzt; Rollenwechsel erzeugt keine zusätzlichen Räume.
            var personenJson = szenario.GetProperty("personen").EnumerateArray().ToArray();
            var personen = personenJson.Select(p => new PersonalDefinition(S(p, "id"), S(p, "stammrolle"),
                p.GetProperty("qualifikationen").EnumerateArray().Select(q => q.GetString()!))).ToArray();
            var starts = szenario.GetProperty("starts").EnumerateArray().ToDictionary(p => S(p, "personal_id"), p => S(p, "arbeitsplatz_id"));
            var plan = new PersonalEinsatzplan(personen, plaetze, starts, wege);
            var varianten = new List<object>();
            (int, double)[]? alteAnkuenfte = null;
            foreach (bool dynamisch in new[] { false, true })
            {
                // Jeden Lauf mit neu geladener Konfiguration starten. Der Seed stammt
                // aus dieser Konfiguration, nicht aus einer hier neu gezogenen Zufallszahl.
                // Anschließend gelten die Öffnungsdauer und Personalzahlen des Szenarios.
                OriginalSimulation.KonfigurationLaden();
                OriginalSimulation.OeffnungsdauerSetzen(dauer);
                var zahlen = Rollen.ToDictionary(r => r, r => personenJson.Count(p => S(p, dynamisch || rollenvergleich ? "stammrolle" : "einsatzrolle") == r));
                // Im Rollenvergleich zählen die Stammrollen. Im bisherigen Ablauf des
                // alternativen Bisher/Neu-Vergleichs zählen dagegen die Einsatzrollen.
                // Legacy-Ressourcen und Prognosemodell benötigen Mindestkapazität eins.
                // Die echten Zahlen (auch null) bleiben in "zahlen" für die Ausgabe erhalten.
                // In den Läufen mit Personalpool bedient nur die tatsächlich vorhandene
                // Besetzung. Die Mindestkapazität erzeugt dort keine zusätzliche Person,
                // kann aber die Prognose bei vollständig fehlenden Rollen beeinflussen.
                OriginalSimulation.PersonalzahlenSetzen(zahlen.ToDictionary(p => p.Key, p => Math.Max(1, p.Value)));
                OriginalSimulation.LayoutKonfigurationAnwenden(plaetze.Where(p => p.Rolle == "Arzt").Select(p => p.RaumId).Distinct().Count(),
                    plaetze.Where(p => p.Rolle == "Schwester").Select(p => p.RaumId).Distinct().Count(), plaetze.Count(p => p.Rolle == "Rezeption"), 100, 100, 100);
                // Der Ereignismitschnitt enthält u. a. Eintritt, Behandlungsbeginn und
                // Behandlungsende sowie die zugeordnete Personal-ID. Aus ihm lassen sich
                // später Behandlungszeiten je Person und abgeschlossene Aufgaben bestimmen.
                var events = new List<SimulationLiveEvent>();
                // Startorte und Qualifikationen bleiben gleich; ohne Rollenwechsel
                // fuehrt der Pool jede Person ausschliesslich in ihrer Stammrollenliste.
                var ohne = rollenvergleich && !dynamisch ? new PersonalEinsatzplan(personen,
                    plaetze, starts, wege, rollenwechselErlaubt: false) : null;
                var lauf = OriginalSimulation.Vorbereiten(events.Add, dynamisch ? plan : ohne);
                // Ein Weg bleibt über mehrere Simulationsereignisse sichtbar. Der HashSet
                // zählt dieselbe Fahrt (Person, Ziel, Abfahrt, Ankunft) deshalb nur einmal.
                // Patientengehzeiten werden hier nicht als Personalbewegung mitgezählt.
                var intervalle = new HashSet<(string Id, string? Ziel, double Von, double Bis)>();
                while (lauf.Umgebung.Peek() < lauf.Umgebung.StartDate + lauf.MaximaleDauer)
                {
                    lauf.Umgebung.Step();
                    if (lauf.Personalpool is null) continue;
                    double minute = (lauf.Umgebung.Now - lauf.Umgebung.StartDate).TotalMinutes;
                    foreach (var p in lauf.Personalpool.ZustaendeLesen(minute))
                        if (p.Zustand == PersonalStatus.Unterwegs) intervalle.Add((p.Id, p.ZielId, p.AbfahrtMinute, p.AnkunftMinute));
                }
                var arbeit = personen.ToDictionary(p => p.Id, _ => 0.0);
                var weg = personen.ToDictionary(p => p.Id, _ => 0.0);
                // Für die Auslastung zählt nur der Anteil innerhalb [0, Öffnungsdauer].
                // Beispiel: Fahrt von Minute 479 bis 482 bei 480 Minuten Öffnungszeit
                // ergibt eine Minute Bewegungszeit. Nachlaufzeit erhöht die Auslastung nicht.
                foreach (var w in intervalle) weg[w.Id] += Math.Max(0, Math.Min(dauer, w.Bis) - Math.Max(0, w.Von));
                double behandlung = 0;
                // Aufgaben anhand der zugehörigen Start-/Endereignisse paaren, getrennt
                // nach Station. Die Patient-ID verbindet jeweils Beginn und Ende.
                // Nach einem abgeschlossenen Rezeptionsbesuch kann dieselbe Patient-ID
                // später erneut verwendet werden, z. B. für eine zweite Anmeldung/Abwicklung.
                foreach (var (anfang, ende) in new[] { ("startet_rezeption", "beendet_rezeption"), ("startet_schwester_prozess", "beendet_schwester_prozess"), ("startet_arzt_behandlung", "beendet_arzt_behandlung") })
                {
                    var offen = new Dictionary<int, SimulationLiveEvent>();
                    foreach (var e in events)
                    {
                        if (e.EventTyp == anfang) offen[e.PatientId] = e;
                        if (e.EventTyp == ende && offen.Remove(e.PatientId, out var start))
                        {
                            double minuten = Math.Max(0, Math.Min(dauer, e.Zeit) - Math.Min(dauer, start.Zeit));
                            behandlung += minuten;
                            // Zeit der ausführenden Person gutschreiben, unabhängig von
                            // deren Stammrolle: Eine Schwester an der Rezeption arbeitet
                            // hier für ihre eigene personenbezogene Behandlungsstatistik.
                            if (start.PersonalId is { } id) arbeit[id] += minuten;
                        }
                    }
                    // Eine noch offene Behandlung würde die Summen unvollständig machen.
                    // In diesem Fall kein scheinbar vollständiges Ergebnis zurückliefern.
                    if (offen.Count != 0) throw new InvalidOperationException("Offene Behandlung am Ende des Nachlaufs.");
                }
                // Vergleichbarkeit innerhalb dieses Szenarios absichern: IDs, Reihenfolge
                // und Zeiten der Patienteneintritte müssen zwischen beiden Varianten gleich
                // sein. Das garantiert nicht gleiche Wartezeiten oder gleiche Abschlusszahlen.
                var ankuenfte = events.Where(e => e.EventTyp == "betritt_klinik").Select(e => (e.PatientId, e.Zeit)).ToArray();
                if (alteAnkuenfte is not null && !ankuenfte.SequenceEqual(alteAnkuenfte)) throw new InvalidOperationException("Patienteneintritte weichen ab.");
                alteAnkuenfte = ankuenfte;
                // Im Rollenvergleich muss jede Behandlungsminute genau einer Person
                // zugeordnet sein. Kleine Gleitkommaabweichungen bis 1e-6 sind erlaubt.
                if (rollenvergleich && Math.Abs(arbeit.Values.Sum() - behandlung) > 1e-6) throw new InvalidOperationException("Personenzeit weicht ab.");
                var d = lauf.Daten;
                var wartenRezeption = ReineWartezeiten(events, "Rezeption");
                var wartenSchwester = ReineWartezeiten(events, "Schwester");
                var wartenArzt = ReineWartezeiten(events, "Arzt");
                // Fachliche Bedeutung der ausgegebenen Zeitwerte:
                // - reineWartezeitRezeption/Schwester/Arzt: Zeit im Wartebereich bis zum
                //   Bedien-/Behandlungsbeginn abzüglich der eigenen Patientenbewegung.
                //   Der Ereignisstrom wird nur ausgewertet; der Simulationsablauf bleibt gleich.
                //   Es zählen nur tatsächlich begonnene Bedienungen; abgebrochene bzw.
                //   unbediente Fälle erhalten keinen künstlichen Wartezeitwert null.
                // Die bisherigen Kernkennzahlen bleiben für andere Auswertungen im JSON erhalten:
                // - wartezeitRezeption/Schwester/Arzt: bisherige Kernmessung inkl. letzter Wege.
                // - gesamtprozesszeit: Eintritt bis Austritt bei vollständig abgeschlossenen
                //   Patientenabläufen, einschließlich Warten, Behandlung und Patientenwegen.
                // - messungen: jeweilige Stichprobengröße n. An der Rezeption kann ein Patient
                //   mehr als eine Messung erzeugen; n ist dort nicht die Zahl eindeutiger Patienten.
                // - maximale...: größter beobachteter Wert, kein theoretischer Grenzwert.
                // Die Zeitstatistiken werden aus dem gesamten ausgewerteten Lauf übernommen;
                // nur die Auslastungszeiten oben sind ausdrücklich auf die Öffnungszeit begrenzt.
                // Bei unterschiedlichen bedienten/abgeschlossenen Fallzahlen sind Mittelwerte
                // nur eingeschränkt vergleichbar, weil sie unterschiedliche Teilgruppen betreffen.
                //
                // Auslastungsformeln:
                // Person = 100 * Personenminuten / Öffnungsdauer.
                // Team = 100 * Summe Personenminuten / (Öffnungsdauer * Personenanzahl).
                // Teamwerte sind damit ein Mittel je Person, keine Summe der Prozentwerte.
                // Behandlung und Bewegung werden getrennt geliefert; ihre Summe ergibt
                // die in den gestapelten Balken dargestellte Gesamtauslastung.
                // Der Rest ist sonstige Zeit, etwa Leerlauf, keine weitere Behandlungszeit.
                varianten.Add(new { variante = rollenvergleich ? (dynamisch ? "Mit Rollenwechsel" : "Ohne Rollenwechsel") : (dynamisch ? "Neu" : "Bisher"),
                    personal = zahlen, personen = personen.Length, ankuenfteGleich = true, patienten = ankuenfte.Length,
                    arztBegonnen = d.AnzahlBehandeltHit, arztAbgeschlossen = events.Count(e => e.EventTyp == "beendet_arzt_behandlung"), abgebrochen = d.AnzahlAbgebrochenMiss,
                    reineWartezeitRezeption = Mittelwert(wartenRezeption.Select(w => w.Minuten).ToList()),
                    reineWartezeitSchwester = Mittelwert(wartenSchwester.Select(w => w.Minuten).ToList()),
                    reineWartezeitArzt = Mittelwert(wartenArzt.Select(w => w.Minuten).ToList()),
                    wartezeitRezeption = Mittelwert(d.RezeptionsWartezeiten), wartezeitSchwester = Mittelwert(d.SchwesternWartezeiten), wartezeitArzt = Mittelwert(d.Wartezeiten), gesamtprozesszeit = Mittelwert(d.Gesamtprozesszeiten),
                    maximaleWartezeitRezeption = Maximum(d.RezeptionsWartezeiten), maximaleWartezeitSchwester = Maximum(d.SchwesternWartezeiten), maximaleWartezeitArzt = Maximum(d.Wartezeiten), maximaleGesamtprozesszeit = Maximum(d.Gesamtprozesszeiten),
                    messungen = new { reineWartezeitRezeption = wartenRezeption.Count, reineWartezeitSchwester = wartenSchwester.Count,
                        reineWartezeitArzt = wartenArzt.Count,
                        wartezeitRezeption = d.RezeptionsWartezeiten.Count, wartezeitSchwester = d.SchwesternWartezeiten.Count, wartezeitArzt = d.Wartezeiten.Count, gesamtprozesszeit = d.Gesamtprozesszeiten.Count },
                    behandlungsauslastungProzent = 100 * behandlung / (dauer * personen.Length), personenauslastungProzent = arbeit.ToDictionary(p => p.Key, p => 100 * p.Value / dauer),
                    wegeauslastungProzent = 100 * weg.Values.Sum() / (dauer * personen.Length), wegeauslastungProPersonProzent = weg.ToDictionary(p => p.Key, p => 100 * p.Value / dauer) });
            }
            string hinweis = szenario.TryGetProperty("hinweis", out var h) ? h.GetString()! : "Vor dem Lauf vorbereiteter Grundriss; eine Person je Behandlungsraum.";
            // Die bestehende Prognose-Näherung ausdrücklich sichtbar machen, falls eine
            // der hier geprüften Stammrollen Rezeption/Schwester vollständig entfallen ist.
            if (personen.All(p => p.Stammrolle != "Rezeption") || personen.All(p => p.Stammrolle != "Schwester"))
                hinweis += " Prognose-Naeherung: Das bisherige Prognosemodell nimmt weiterhin mindestens eine Kapazitaet je Rolle an.";
            resultate.Add(new { szenario = S(szenario, "name"), hinweis, varianten,
                raeume = Rollen.ToDictionary(r => r, r => plaetze.Where(p => p.Rolle == r).Select(p => p.RaumId).Distinct().Count()) });
        }
        // Die Oberfläche erhält alle Szenarien mit ihren beiden Varianten sowie
        // Metadaten und ausgeschlossene Zugänge. Differenzbalken berechnet die Anzeige
        // daraus als "mit Rollenwechsel minus ohne Rollenwechsel"; ein negativer
        // Zeitunterschied bedeutet eine kürzere mittlere Zeit in der zweiten Variante.
        return JsonSerializer.Serialize(new { vergleich = "Vorbereiteter Grundriss mit/ohne Rollenwechsel",
            wartezeitDefinition = "Reine Stationswartezeit pro bedientem Besuch ohne Patientenwege und ohne Bedien-/Behandlungszeit.", seed = OriginalSimulation.Seed,
            oeffnungsdauerMinuten = dauer, resultate, ausgeschlossen = optionen.RootElement.GetProperty("ausgeschlossen") }, new JsonSerializerOptions { WriteIndented = true });
    }

    /// <summary>
    /// Ermittelt reine Wartezeiten aus dem unveränderten Ereignisstrom des Kerns.
    /// Beginn: Ankunft an der Rezeption bzw. im jeweiligen Wartezimmer. Ein Direktzugang
    /// ohne Wartezimmer beginnt spätestens beim Weg zur Station. Ende: tatsächlicher
    /// Bedien-/Behandlungsbeginn. Der letzte Patientenweg wird von dieser Spanne abgezogen.
    /// Warten auf noch anreisendes Personal bleibt Warten; Personalwege werden nicht
    /// pauschal abgezogen, da der Patient sich währenddessen nicht selbst bewegen muss.
    /// Nur begonnene Bedienungen werden erfasst; Abbrüche verwerfen die offene Messung.
    /// </summary>
    internal static List<(int PatientId, double Minuten)> ReineWartezeiten(IReadOnlyList<SimulationLiveEvent> ereignisse, string rolle)
    {
        var (beginn, zweiterBeginn, weg, bedienbeginn) = rolle switch
        {
            "Rezeption" => ("betritt_rezeption_warteschlange", "betritt_rezeption_warteschlange", "geht_zum_rezeptionsplatz", "startet_rezeption"),
            "Schwester" => ("betritt_wartezimmer_schwester", "betritt_schwester_warteschlange", "geht_zur_schwester", "startet_schwester_prozess"),
            "Arzt" => ("betritt_wartezimmer_fuer_arzt", "betritt_wartezimmer_fuer_arzt", "geht_zum_arzt", "startet_arzt_behandlung"),
            _ => throw new ArgumentException("Unbekannte Wartezeitrolle: " + rolle)
        };
        var offen = new Dictionary<int, (double Beginn, double Weg)>();
        var messungen = new List<(int PatientId, double Minuten)>();
        foreach (var e in ereignisse)
        {
            if (e.EventTyp is "geht_zum_ausgang" or "verlaesst_klinik" ||
                e.EventTyp.StartsWith("bricht_ab_", StringComparison.Ordinal) || e.EventTyp.StartsWith("abgewiesen_", StringComparison.Ordinal))
            {
                offen.Remove(e.PatientId);
                continue;
            }
            // Wartezimmer und Warteschlangenbeginn können beide für denselben Besuch
            // auftreten. Der frühere Beginn bleibt erhalten; ein Direktweg ergänzt ihn nur.
            if (e.EventTyp == beginn || e.EventTyp == zweiterBeginn || e.EventTyp == weg)
                offen.TryAdd(e.PatientId, (e.Zeit, 0));
            if (e.EventTyp == weg && offen.TryGetValue(e.PatientId, out var ankunft))
                offen[e.PatientId] = (ankunft.Beginn, ankunft.Weg + Math.Max(0, e.BewegungsdauerMinuten));
            if (e.EventTyp == bedienbeginn)
            {
                // Ein direkter Bedienbeginn ohne vorherigen Wartebeginn bedeutet null Warten.
                bool hatBeginn = offen.Remove(e.PatientId, out var intervall);
                double minuten = hatBeginn ? Math.Max(0, e.Zeit - intervall.Beginn - intervall.Weg) : 0;
                messungen.Add((e.PatientId, minuten));
            }
        }
        return messungen;
    }

    // Pflichtfeld als Text lesen. Fehlende Felder oder ein falscher JSON-Typ führen zu
    // einer Ausnahme. Das ! unterdrückt nur die Compiler-Nullwarnung; es validiert nicht.
    private static string S(JsonElement e, string key) => e.GetProperty(key).GetString()!;
    // Keine Messungen bedeutet "nicht verfügbar" (JSON null), nicht null Minuten.
    // Das verhindert, dass eine unbediente Rolle als besonders kurze Wartezeit erscheint.
    private static double? Mittelwert(List<double> werte) => werte.Count == 0 ? null : werte.Average();
    // Dieselbe Unterscheidung gilt für den größten beobachteten Wert einer leeren Liste.
    private static double? Maximum(List<double> werte) => werte.Count == 0 ? null : werte.Max();
}
