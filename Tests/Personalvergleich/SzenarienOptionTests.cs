using System.Text.Json.Nodes;
using Praxis.Visualisierung.Anbindung;

internal static class SzenarienOptionTests
{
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
