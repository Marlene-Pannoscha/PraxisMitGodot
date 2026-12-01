using Godot;
using PraxisSimulation.Core;
using GArray = Godot.Collections.Array;
using GDictionary = Godot.Collections.Dictionary;

public partial class StationsberichtBridge : RefCounted
{
    public GDictionary Berechnen(GArray ereignisse, double ende, double oeffnungsdauer) =>
        Darstellen(StationsAuswertung.Berechnen(ereignisse.Select(EreignisLesen), ende, oeffnungsdauer),
            mitEinzeldauern: true);

    internal static GDictionary Darstellen(Stationsbericht bericht, bool mitEinzeldauern = false)
    {
        var stationen = new GDictionary();
        foreach (var (name, station) in bericht.Stationen)
        {
            var daten = new GDictionary
            {
                ["warten"] = Reihe(station.Warten, mitEinzeldauern),
                ["service"] = Reihe(station.Bedienung, mitEinzeldauern),
                ["wartezeit_bis_beginn"] = Statistik(station.WartezeitBisBeginn)
            };
            if (mitEinzeldauern) daten["bis_beginn"] = station.BisBeginn.ToArray();
            stationen[name] = daten;
        }

        return new()
        {
            ["dauer"] = bericht.Dauer, ["oeffnungsdauer"] = bericht.Oeffnungsdauer,
            ["nachlauf"] = bericht.Nachlauf, ["stationen"] = stationen
        };
    }

    internal static Stationsereignis EreignisLesen(Variant wert)
    {
        var ev = wert.AsGodotDictionary();
        return new(ev["zeit"].AsDouble(), ev["eventTyp"].AsString(), ev["patientId"].AsInt32());
    }

    internal static GDictionary BelegungDarstellen(StationsAuswertung.Lauf lauf)
    {
        var (inPraxis, wartend, inBedienung) = lauf.Belegung();
        return new() { ["in_praxis"] = inPraxis, ["wartend"] = wartend, ["in_bedienung"] = inBedienung };
    }

    private static GDictionary Reihe(Bestandsreihe reihe, bool mitEinzeldauern)
    {
        var daten = new GDictionary
        {
            ["punkte"] = reihe.Punkte.Select(p => new Vector2((float)p.Minute, p.Anzahl)).ToArray(),
            ["mittel_bestand"] = reihe.Mittelbestand, ["maximal"] = reihe.Maximum,
            ["offen"] = reihe.Offen, ["statistik"] = Statistik(reihe.Statistik)
        };
        if (mitEinzeldauern) daten["dauern"] = reihe.Dauern.ToArray();
        return daten;
    }

    private static GDictionary Statistik(Dauerstatistik statistik) => new()
    {
        ["anzahl"] = statistik.Anzahl, ["mittelwert"] = statistik.Mittelwert, ["maximum"] = statistik.Maximum
    };
}
