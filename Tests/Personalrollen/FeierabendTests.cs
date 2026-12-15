using Praxis.Visualisierung.Anbindung;
using simSharpSimulation;
using SimSharp;

internal static class FeierabendTests
{
    public static void Pruefe(PersonalEinsatzplan plan)
    {
        var eigenschaft = typeof(SimulationsDaten).Assembly
            .GetType("simSharpSimulation.SimulationKonfiguration", true)!
            .GetProperty("SIMULATIONSDAUER")!;
        double vorher = (double)eigenschaft.GetValue(null)!;
        eigenschaft.SetValue(null, 0.5);
        try
        {
            PruefeUnvollstaendigenWeg(plan);
            PruefeBegonneneBehandlung(plan);
        }
        finally
        {
            eigenschaft.SetValue(null, vorher);
        }
    }

    private static void PruefeUnvollstaendigenWeg(PersonalEinsatzplan plan)
    {
        var env = new Simulation();
        var pool = new PersonalRollenPool(env, plan, 2, 0.5);
        var daten = new SimulationsDaten();
        var events = new List<SimulationLiveEvent>();
        daten.LiveEventOccurred += events.Add;
        env.Process(DynamischePersonalPhase.Durchlaufe(env, 1, "Schwester", pool, PatientenTyp.Kurz,
            0, true, TimeSpan.FromMinutes(0.25), TimeSpan.Zero, 2, daten,
            new BehandlungsPhaseErgebnis(), new PrognoseRessourcenStatus(1)));
        env.Run(TimeSpan.FromMinutes(0.6));
        PersonalrollenAssertions.Assert(events.Any(e => e.EventTyp == "bricht_ab_wegen_feierabend_schwester" && e.Zeit == 0.5) &&
            events.All(e => e.EventTyp != "startet_schwester_prozess") &&
            pool.ZustaendeLesen(0.6).Single().Zustand == PersonalStatus.Unterwegs,
            "Feierabend bricht vor Personalankunft ab, ohne Behandlung oder Teleport");
        env.Run(TimeSpan.FromMinutes(0.5));
        PersonalrollenAssertions.Assert(pool.ZustaendeLesen(1.1).Single().Zustand == PersonalStatus.Frei &&
            pool.AnzahlWartend == 0,
            "Abgebrochener Weg gibt Person und Platz nach Ankunft frei");
    }

    private static void PruefeBegonneneBehandlung(PersonalEinsatzplan plan)
    {
        var env = new Simulation();
        var pool = new PersonalRollenPool(env, plan, 2, 0.5);
        var daten = new SimulationsDaten();
        var events = new List<SimulationLiveEvent>();
        daten.LiveEventOccurred += events.Add;
        foreach (var (patient, rolle) in new[] { (1, "Rezeption"), (2, "Schwester") })
            env.Process(DynamischePersonalPhase.Durchlaufe(env, patient, rolle, pool, PatientenTyp.Kurz,
                0, true, TimeSpan.Zero, TimeSpan.Zero, 2, daten,
                new BehandlungsPhaseErgebnis(), new PrognoseRessourcenStatus(1)));
        env.Run(TimeSpan.FromMinutes(3));
        PersonalrollenAssertions.Assert(events.Any(e => e.EventTyp == "beendet_rezeption" && e.Zeit == 2) &&
            events.All(e => e.EventTyp != "startet_schwester_prozess") && pool.AnzahlWartend == 0,
            "Begonnene Behandlung endet nach Feierabend; wartende Anfrage wird storniert");
    }
}
