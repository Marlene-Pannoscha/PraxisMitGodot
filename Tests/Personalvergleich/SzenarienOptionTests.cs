using System.Text.Json.Nodes;
using Praxis.Visualisierung.Anbindung;
using simSharpSimulation;

internal static class SzenarienOptionTests
{
    public static void PruefeWartezeiten()
    {
        static SimulationLiveEvent E(double zeit, string typ, int id = 1, double weg = 0) =>
            new(zeit, typ, id, "", "", null, null, weg);
        static void Sicher(bool ok, string text)
        {
            if (!ok) throw new InvalidOperationException(text);
        }
        var rezeption = PersonalSzenarienVergleich.ReineWartezeiten([
            E(0, "betritt_rezeption_warteschlange"), E(3, "geht_zum_rezeptionsplatz", weg: 2),
            E(8, "startet_rezeption"), E(80, "beendet_rezeption"),
            E(100, "betritt_rezeption_warteschlange"), E(100, "geht_zum_rezeptionsplatz", weg: 1), E(101, "startet_rezeption")
        ], "Rezeption");
        Sicher(rezeption.Count == 2 && rezeption[0].Minuten == 6 && rezeption[1].Minuten == 0,
            "Patientenweg und Bedienung zaehlen nicht; Warten auf Personal und zweiter Besuch zaehlen korrekt");
        var arzt = PersonalSzenarienVergleich.ReineWartezeiten([
            E(2, "betritt_wartezimmer_fuer_arzt"), E(3, "betritt_wartezimmer_fuer_arzt", 2),
            E(5, "verlaesst_wartezimmer_fuer_arzt"), E(5, "geht_zum_arzt", weg: 2), E(7, "startet_arzt_behandlung"),
            E(9, "geht_zum_ausgang", 2), E(10, "startet_arzt_behandlung", 3)
        ], "Arzt");
        Sicher(arzt.Count == 2 && arzt[0].Minuten == 3 && arzt[1].Minuten == 0,
            "Arztwartezeit schliesst den Weg aus; Abbruch wird ausgelassen, Direktbedienung hat null Wartezeit");
        var schwester = PersonalSzenarienVergleich.ReineWartezeiten([
            E(1, "geht_zur_schwester", weg: 2), E(1, "betritt_wartezimmer_schwester", 2),
            E(3, "startet_schwester_prozess"), E(3, "betritt_schwester_warteschlange", 2),
            E(8, "geht_zur_schwester", 2, 1), E(10, "startet_schwester_prozess", 2), E(500, "beendet_schwester_prozess", 2)
        ], "Schwester");
        Sicher(schwester.Count == 2 && schwester[0].Minuten == 0 && schwester[1].Minuten == 8,
            "Schwesterdirektzugang und Wartezimmer plus Queue werden ohne doppelte Messung ausgewertet");
        Console.WriteLine("REINE WARTEZEITEN: BESTANDEN (ohne Wege/Behandlung, Personalwarten, Direktzugang, Abbruch, zweite Rezeption)");
    }

    public static void Pruefe(string json)
    {
        static void Sicher(bool ok, string text)
        {
            if (!ok) throw new InvalidOperationException(text);
        }
        var basis = JsonNode.Parse(json)!.AsObject();
        var original = basis.ToJsonString();
        var normal = JsonNode.Parse(PersonalSzenarienVergleich.Optionen(json))!;
        var szenarien = normal["szenarien"]!.AsArray();
        Sicher(szenarien.Count == 5, "Zwei belegte Arztzimmer/ein belegter Schwesterraum: nur Rezeptionszugang und drei Abgaenge");
        Sicher(!szenarien.Any(s => s!["name"]!.GetValue<string>().Contains("weiterer Arzt")), "Kein Arztszenario ohne vorbereiteten dritten Raum");
        Sicher(normal["ausgeschlossen"]!.AsArray().Count == 2, "Fehlende Schwester- und Arztzimmer werden erklaert");
        Sicher(basis.ToJsonString() == original, "Optionen veraendern die Eingabe nicht");
        var a3 = basis["arbeitsplaetze"]!.AsArray()[1]!.DeepClone();
        a3["id"] = "arzt_3";
        a3["raum_id"] = "Arzt3";
        basis["arbeitsplaetze"]!.AsArray().Add(a3);
        var erweitert = JsonNode.Parse(PersonalSzenarienVergleich.Optionen(basis.ToJsonString()))!;
        var mitArzt = erweitert["szenarien"]!.AsArray().Single(s => s!["name"]!.GetValue<string>().Contains("weiterer Arzt"))!;
        Sicher(mitArzt["personen"]!.AsArray().Any(p => p!["id"]!.GetValue<string>() == "A3") &&
            mitArzt["starts"]!.AsArray().Any(p => p!["personal_id"]!.GetValue<string>() == "A3" && p["arbeitsplatz_id"]!.GetValue<string>() == "arzt_3"),
            "Ein bereits vorbereiteter dritter Raum erlaubt A3");
        a3["raum_id"] = "Arzt2";
        basis["arbeitsplaetze"]!.AsArray()[^1] = a3.DeepClone();
        var gleicherRaum = JsonNode.Parse(PersonalSzenarienVergleich.Optionen(basis.ToJsonString()))!;
        Sicher(!gleicherRaum["szenarien"]!.AsArray().Any(s => s!["name"]!.GetValue<string>().Contains("weiterer Arzt")),
            "Ein zweiter Tisch im belegten Arztzimmer ersetzt keinen freien Raum");
        Console.WriteLine("SZENARIENOPTIONEN: BESTANDEN (vorbereitete Raeume, Zugaenge/Abgaenge, unveraenderter Grundriss)");
    }
}
