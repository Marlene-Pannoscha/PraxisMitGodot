using System.Text.Json;
using Praxis.Visualisierung.Anbindung;
using simSharpSimulation;

bool rollenvergleich = args.Length == 3 && args[2] == "--rollenvergleich";
if (args.Length != 2 && !rollenvergleich) throw new ArgumentException("Plan-JSON und Ergebnis-JSON, optional --rollenvergleich angeben.");
using var doc = JsonDocument.Parse(File.ReadAllText(args[0]));
var root = doc.RootElement;
var plaetze = root.GetProperty("arbeitsplaetze").EnumerateArray().Select(p => new PersonalArbeitsplatz(
    S(p, "id"), S(p, "qualifikation"), S(p, "raum_id"),
    p.GetProperty("position")[0].GetDouble(), p.GetProperty("position")[1].GetDouble())).ToArray();
var wege = root.GetProperty("wege").EnumerateArray().Select(w => new PersonalWeg(S(w, "von"), S(w, "nach"),
    w.GetProperty("punkte").EnumerateArray().Select(p => new PersonalWegpunkt(p[0].GetDouble(), p[1].GetDouble())).ToArray())).ToArray();
string[] rollen = ["Rezeption", "Schwester", "Arzt"];
var resultate = new List<object>();
foreach (var szenario in root.GetProperty("szenarien").EnumerateArray())
{
    var personenJson = szenario.GetProperty("personen").EnumerateArray().ToArray();
    var personen = personenJson.Select(p => new PersonalDefinition(S(p, "id"), S(p, "stammrolle"),
        p.GetProperty("qualifikationen").EnumerateArray().Select(q => q.GetString()!))).ToArray();
    var starts = szenario.GetProperty("starts").EnumerateArray().ToDictionary(p => S(p, "personal_id"), p => S(p, "arbeitsplatz_id"));
    var plan = new PersonalEinsatzplan(personen, plaetze, starts, wege);
    var varianten = new List<object>();
    List<SimulationLiveEvent>? alteEvents = null;
    foreach (bool dynamisch in new[] { false, true })
    {
        OriginalSimulation.KonfigurationLaden();
        var zahlen = rollen.ToDictionary(r => r, r => personenJson.Count(p => S(p, dynamisch || rollenvergleich ? "stammrolle" : "einsatzrolle") == r));
        OriginalSimulation.PersonalzahlenSetzen(zahlen);
        // Derselbe Raumgrundriss fuer beide Varianten; die neue Variante reserviert konkrete Plaetze.
        OriginalSimulation.LayoutKonfigurationAnwenden(
            plaetze.Where(p => p.Rolle == "Arzt").Select(p => p.RaumId).Distinct().Count(),
            plaetze.Where(p => p.Rolle == "Schwester").Select(p => p.RaumId).Distinct().Count(),
            plaetze.Count(p => p.Rolle == "Rezeption"), 100, 100, 100);
        var events = new List<SimulationLiveEvent>();
        var nurStammrolle = rollenvergleich && !dynamisch
            ? new PersonalEinsatzplan(personen.Select(p => new PersonalDefinition(p.Id, p.Stammrolle, new[] { p.Stammrolle })), plaetze, starts, wege)
            : null;
        var lauf = OriginalSimulation.Vorbereiten(events.Add, dynamisch ? plan : nurStammrolle);
        lauf.Umgebung.Run(lauf.MaximaleDauer);
        var d = lauf.Daten;
        double dauer = OriginalSimulation.Oeffnungsdauer;
        // Reine Behandlungszeit innerhalb der Oeffnungszeit, ohne Wege/Reservierungszeit.
        double behandlung = 0;
        var arbeitProPerson = personen.ToDictionary(p => p.Id, _ => 0.0);
        foreach (var (anfang, ende) in new[] { ("startet_rezeption", "beendet_rezeption"),
            ("startet_schwester_prozess", "beendet_schwester_prozess"), ("startet_arzt_behandlung", "beendet_arzt_behandlung") })
        {
            var offen = new Dictionary<int, SimulationLiveEvent>();
            foreach (var e in events)
            {
                if (e.EventTyp == anfang) offen[e.PatientId] = e;
                if (e.EventTyp == ende && offen.Remove(e.PatientId, out var start))
                {
                    double minuten = Math.Max(0, Math.Min(dauer, e.Zeit) - Math.Min(dauer, start.Zeit));
                    behandlung += minuten;
                    if (start.PersonalId is { } id) arbeitProPerson[id] += minuten;
                }
            }
            if (offen.Count != 0) throw new InvalidOperationException("Offene Behandlung am Ende des Nachlaufs.");
        }
        var ankuenfte = events.Where(e => e.EventTyp == "betritt_klinik").Select(e => (e.PatientId, e.Zeit)).ToArray();
        bool gleicheAnkuenfte = !dynamisch || ankuenfte.SequenceEqual(alteEvents!.Where(e => e.EventTyp == "betritt_klinik").Select(e => (e.PatientId, e.Zeit)));
        if (!dynamisch) alteEvents = events;
        if (!gleicheAnkuenfte) throw new InvalidOperationException("Patienteneintritte unterscheiden sich zwischen den Varianten.");
        if (rollenvergleich && Math.Abs(arbeitProPerson.Values.Sum() - behandlung) > 1e-6)
            throw new InvalidOperationException("Personenbezogene Behandlungszeit stimmt nicht mit Teamzeit überein.");
        var wechsel = events.Where(e => e.PersonalId is not null && e.EventTyp.StartsWith("startet_"))
            .GroupBy(e => e.PersonalId).Where(g => g.Select(e => e.PersonalRolle).Distinct().Count() > 1).Select(g => g.Key).ToArray();
        varianten.Add(new {
            variante = rollenvergleich ? (dynamisch ? "Mit Rollenwechsel" : "Ohne Rollenwechsel, nur Stammrolle")
                : (dynamisch ? "Neu: gemeinsamer Rollenpool" : "Bisher: feste Startrollen"),
            personal = zahlen, personen = personen.Length, ankuenfteGleich = gleicheAnkuenfte,
            patienten = ankuenfte.Length, arztBegonnen = d.AnzahlBehandeltHit,
            arztAbgeschlossen = events.Count(e => e.EventTyp == "beendet_arzt_behandlung"),
            abgebrochen = d.AnzahlAbgebrochenMiss,
            wartezeitRezeption = d.DurchschnittlicheWartezeitRezeption,
            wartezeitSchwester = d.DurchschnittlicheWartezeitSchwester,
            wartezeitArzt = d.DurchschnittlicheWartezeitArzt,
            gesamtprozesszeit = d.DurchschnittlicheGesamtprozesszeit,
            maximaleWartezeitRezeption = d.RezeptionsWartezeiten.DefaultIfEmpty().Max(),
            maximaleWartezeitSchwester = d.SchwesternWartezeiten.DefaultIfEmpty().Max(),
            maximaleWartezeitArzt = d.Wartezeiten.DefaultIfEmpty().Max(),
            maximaleGesamtprozesszeit = d.Gesamtprozesszeiten.DefaultIfEmpty().Max(),
            behandlungsauslastungProzent = 100 * behandlung / (dauer * personen.Length),
            personenauslastungProzent = arbeitProPerson.ToDictionary(p => p.Key, p => 100 * p.Value / dauer),
            rollenwechselPersonen = wechsel
        });
    }
    resultate.Add(new { szenario = S(szenario, "name"), varianten });
}
var ausgabe = JsonSerializer.Serialize(new { vergleich = rollenvergleich ? "Neuer Ablauf mit/ohne Rollenwechsel" : "Bisheriger/neuer Ablauf", seed = OriginalSimulation.Seed,
    oeffnungsdauerMinuten = OriginalSimulation.Oeffnungsdauer, resultate }, new JsonSerializerOptions { WriteIndented = true });
File.WriteAllText(args[1], ausgabe);
Console.WriteLine(ausgabe);
static string S(JsonElement e, string key) => e.GetProperty(key).GetString()!;
