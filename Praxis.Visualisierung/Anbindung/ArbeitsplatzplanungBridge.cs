using Godot;
using PraxisSimulation.Core;
using GArray = Godot.Collections.Array;
using GDictionary = Godot.Collections.Dictionary;

public partial class ArbeitsplatzplanungBridge : RefCounted
{
    public GDictionary Plane(GArray personen, GArray plaetze, GDictionary zuordnungen)
    {
        try
        {
            var festePlaetze = new Dictionary<string, string>(StringComparer.Ordinal);
            foreach (var eintrag in zuordnungen)
                festePlaetze.Add(eintrag.Key.AsString(), eintrag.Value.AsString());

            var belegung = Arbeitsplatzplanung.Plane(
                Eintraege(personen).Select(p => new Personaleinsatz(Text(p, "id"), Text(p, "einsatzrolle"))).ToArray(),
                Arbeitsplaetze(plaetze), festePlaetze);
            var ergebnis = new GArray();
            foreach (var platz in belegung)
                ergebnis.Add(new GDictionary
                {
                    ["personal_id"] = platz.PersonId,
                    ["arbeitsplatz_id"] = platz.PlatzId,
                    ["rolle"] = platz.Rolle,
                    ["kern_nummer"] = platz.KernNummer
                });
            return new GDictionary { ["fehler"] = "", ["plaetze"] = ergebnis };
        }
        catch (ArgumentException ex)
        {
            return Fehler(ex.Message);
        }
    }

    public GDictionary PlaneUmbau(GArray vorher, GArray nachher, GArray altePlaetze, GArray plaetze, GArray aktiv)
    {
        try
        {
            var plan = Arbeitsplatzplanung.PlaneUmbau(Raeume(vorher), Raeume(nachher), Arbeitsplaetze(altePlaetze), Arbeitsplaetze(plaetze),
                Eintraege(aktiv).Select(p => (new Personaleinsatz(Text(p, "personal_id"), Text(p, "rolle")), Text(p, "arbeitsplatz_id"))).ToArray());
            var verbleibend = new GArray();
            foreach (string id in plan.VerbleibendePersonen)
                verbleibend.Add(id);
            var neu = new GArray();
            foreach (var besetzung in plan.ZusaetzlichePersonen)
                neu.Add(new GDictionary { ["rolle"] = besetzung.Rolle, ["arbeitsplatz_id"] = besetzung.PlatzId ?? "" });
            var zuordnungen = new GDictionary();
            foreach (var (personId, platzId) in plan.ErhaltenePlaetze)
                zuordnungen.Add(personId, platzId);
            return new GDictionary
            {
                ["fehler"] = "", ["verbleibend"] = verbleibend, ["neu"] = neu, ["zuordnungen"] = zuordnungen
            };
        }
        catch (ArgumentException ex)
        {
            return Fehler(ex.Message);
        }
    }

    private static IEnumerable<GDictionary> Eintraege(GArray daten) => daten.Select(e => e.AsGodotDictionary());
    private static Arbeitsplatz[] Arbeitsplaetze(GArray daten) => Eintraege(daten)
        .Select(p => new Arbeitsplatz(Text(p, "id"), Text(p, "raum_id"), Text(p, "qualifikation"))).ToArray();
    private static Behandlungsraum[] Raeume(GArray daten) => Eintraege(daten)
        .Select(r => new Behandlungsraum(Text(r, "id"), Text(r, "typ"))).ToArray();
    private static string Text(GDictionary daten, string feld) => daten.TryGetValue(feld, out var wert) ? wert.AsString() : "";
    private static GDictionary Fehler(string text) => new() { ["fehler"] = text, ["plaetze"] = new GArray() };
}
