using Praxis.Visualisierung.Anbindung;
using simSharpSimulation;
using SimSharp;

internal static class BehandlungsprozessTests
{
    public static void Pruefe()
    {
        OriginalSimulation.KonfigurationLaden();
        var plan = PersonalrollenTestdaten.Standardplan();
        var env = new Simulation();
        var pool = new PersonalRollenPool(env, plan, 2);
        var daten = new SimulationsDaten();
        var ereignisse = new List<SimulationLiveEvent>();
        daten.LiveEventOccurred += ereignisse.Add;

        env.Process(DynamischePersonalPhase.Durchlaufe(env, 11, "Schwester", pool,
            PatientenTyp.Kurz, 0, true, TimeSpan.FromMinutes(0.25), TimeSpan.Zero, 2,
            daten, new BehandlungsPhaseErgebnis(), new PrognoseRessourcenStatus(1)));
        env.Run(TimeSpan.FromMinutes(4));

        var beginn = ereignisse.Single(e => e.EventTyp == "startet_schwester_prozess");
        var ende = ereignisse.Single(e => e.EventTyp == "beendet_schwester_prozess");
        PersonalrollenAssertions.Assert(beginn.Zeit == 1 && ende.Zeit == 3,
            "Behandlung startet nach Personalankunft und endet nach voller Dauer");
        PersonalrollenAssertions.Assert(ereignisse
            .Where(e => e.EventTyp is "geht_zur_schwester" or "startet_schwester_prozess")
            .All(e => e.PersonalId == "team_alpha" && e.ArbeitsplatzId == "S"),
            "Patientenereignisse enthalten stabile Personal- und Arbeitsplatz-IDs");

        var kollegin = new PersonalDefinition("team_beta", "Schwester", new[] { "Schwester" });
        var knappEnv = new Simulation();
        var knapp = new PersonalRollenPool(knappEnv,
            new PersonalEinsatzplan(new[]
            {
                new PersonalDefinition("team_alpha", "Rezeption", new[] { "Rezeption", "Schwester" }),
                kollegin
            }, new[]
            {
                new PersonalArbeitsplatz("R", "Rezeption", "Empfang", 0, 0),
                new PersonalArbeitsplatz("S", "Schwester", "Vorbereitung", 60, 0)
            }, new Dictionary<string, string> { ["team_alpha"] = "R", [kollegin.Id] = "S" }, meterProSekunde: 1), 1);
        using var erste = knapp.Anfordern("Schwester");
        using var zweite = knapp.Anfordern("Schwester");
        PersonalrollenAssertions.Assert(erste.Person is not null && zweite.Person is null &&
            knapp.FreiePersonalIds("Schwester").Count == 1,
            "Ohne freien Arbeitsplatz wird keine weitere Person reserviert");
        knappEnv.Run(TimeSpan.FromMinutes(1.1));
        PersonalrollenAssertions.Assert(zweite.Person is null,
            "Ein besetzter Arbeitsplatz bleibt bis zum Aufgabenende gebunden");
        erste.Dispose();
        PersonalrollenAssertions.Assert(zweite.Person?.Id == "team_beta",
            "Freigabe bedient die wartende Aufgabe am frei gewordenen Platz");

        PruefeArztKapazitaet();
    }

    private static void PruefeArztKapazitaet()
    {
        var arzt = new PersonalDefinition("arzt_1", "Arzt", new[] { "Arzt" });
        var arbeitsplatz = new PersonalArbeitsplatz("A1", "Arzt", "Arztzimmer", 0, 0);
        var plan = new PersonalEinsatzplan(new[] { arzt }, new[] { arbeitsplatz },
            new Dictionary<string, string> { [arzt.Id] = arbeitsplatz.Id });
        var env = new Simulation();
        var pool = new PersonalRollenPool(env, plan, 3);
        var daten = new SimulationsDaten();
        var ereignisse = new List<SimulationLiveEvent>();
        daten.LiveEventOccurred += ereignisse.Add;

        foreach (int patientId in new[] { 101, 102 })
            env.Process(DynamischePersonalPhase.Durchlaufe(env, patientId, "Arzt", pool,
                PatientenTyp.Kurz, 0, true, TimeSpan.Zero, TimeSpan.Zero, 2,
                daten, new BehandlungsPhaseErgebnis(), new PrognoseRessourcenStatus(1)));

        env.Run(TimeSpan.FromMinutes(6));
        var beginn = ereignisse.Where(e => e.EventTyp == "startet_arzt_behandlung")
            .OrderBy(e => e.Zeit).ToArray();
        var ende = ereignisse.Where(e => e.EventTyp == "beendet_arzt_behandlung")
            .OrderBy(e => e.Zeit).ToArray();
        PersonalrollenAssertions.Assert(beginn.Length == 2 && ende.Length == 2,
            "Zwei Arztpatienten werden vollständig behandelt");
        PersonalrollenAssertions.Assert(beginn[1].Zeit >= ende[0].Zeit,
            "Ein Arzt behandelt nicht zwei Patienten gleichzeitig bei Kapazität 1");
    }
}
