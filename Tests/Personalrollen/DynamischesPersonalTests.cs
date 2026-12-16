using simSharpSimulation;
using Praxis.Visualisierung.Anbindung;
using SimSharp;
using System.Reflection;

internal static class DynamischesPersonalTests
{
    private static void Sicher(bool bedingung, string text) =>
        PersonalrollenAssertions.Assert(bedingung, text);

    public static void Pruefe()
    {
        RaumzuordnungTests.Pruefe();
        var person = new PersonalDefinition("team_alpha", "Rezeption", new[] { "Rezeption", "Schwester" });
        var plaetze = new[] { new PersonalArbeitsplatz("R", "Rezeption", "Empfang", 0, 0),
            new PersonalArbeitsplatz("S", "Schwester", "Vorbereitung", 60, 0) };
        var plan = new PersonalEinsatzplan(new[] { person }, plaetze,
            new Dictionary<string, string> { [person.Id] = "R" }, meterProSekunde: 1);
        var env = new Simulation();
        var pool = new PersonalRollenPool(env, plan, 42);
        var auftrag = pool.Anfordern("Schwester", patientId: 7);
        Sicher(auftrag.Person?.Id == "team_alpha" && pool.FreiePersonalIds("Rezeption").Count == 0,
            "Qualifikationen, keine ID-Sonderregel, entscheiden ueber den Einsatz");
        env.Run(TimeSpan.FromMinutes(0.5));
        var unterwegs = pool.ZustaendeLesen(0.5).Single();
        Sicher(unterwegs.Zustand == PersonalStatus.Unterwegs && Math.Abs(unterwegs.X - 30) < 1e-8 &&
            unterwegs.StandortId == "R" && unterwegs.ZielId == "S" && unterwegs.PatientId == 7,
            "Standort, Ziel, Aufgabe und halbe Wegstrecke werden im Kern modelliert");
        auftrag.Dispose();
        Sicher(pool.FreiePersonalIds("Schwester").Count == 0 && pool.FreieArbeitsplatzIds("Schwester").Count == 0,
            "Abbruch waehrend eines Weges gibt Person und Platz nicht vorzeitig frei");
        env.Run(TimeSpan.FromMinutes(0.6));
        var frei = pool.ZustaendeLesen(1.1).Single();
        Sicher(frei.Zustand == PersonalStatus.Frei && frei.StandortId == "S" && frei.PatientId is null &&
            pool.FreieArbeitsplatzIds("Schwester").Count == 1, "Nach Ankunft wird die abgebrochene Reservierung freigegeben");
        env.Run(TimeSpan.FromMinutes(1));
        Sicher(pool.ZustaendeLesen(2).Single().StandortId == "S", "Freies Personal bleibt ohne neue Aufgabe am Standort");

        var gesehen = new HashSet<string>();
        var zweiPlaetze = new[] { plaetze[0], plaetze[1], new PersonalArbeitsplatz("S2", "Schwester", "Vorbereitung", 120, 0) };
        for (int seed = 0; seed < 16; seed++)
        {
            var zufall = new PersonalRollenPool(new Simulation(), new PersonalEinsatzplan(new[] { person }, zweiPlaetze,
                new Dictionary<string, string> { [person.Id] = "R" }), seed);
            using var anfrage = zufall.Anfordern("Schwester");
            gesehen.Add(anfrage.Arbeitsplatz!.Id);
        }
        Sicher(gesehen.SetEquals(new[] { "S", "S2" }), "Die Arbeitsplatzwahl ist zufaellig statt an eine Person gebunden");

        // Echter Stationsprozess: Behandlung wartet sowohl auf Patient als auch Personal.
        OriginalSimulation.KonfigurationLaden();
        var phasenEnv = new Simulation();
        var phasenPool = new PersonalRollenPool(phasenEnv, plan, 2);
        var daten = new SimulationsDaten();
        var ereignisse = new List<SimulationLiveEvent>();
        daten.LiveEventOccurred += ereignisse.Add;
        phasenEnv.Process(DynamischePersonalPhase.Durchlaufe(phasenEnv, 11, "Schwester", phasenPool,
            PatientenTyp.Kurz, 0, true, TimeSpan.FromMinutes(0.25), TimeSpan.Zero, 2,
            daten, new BehandlungsPhaseErgebnis(), new PrognoseRessourcenStatus(1)));
        phasenEnv.Run(TimeSpan.FromMinutes(4));
        Sicher(ereignisse.Single(e => e.EventTyp == "startet_schwester_prozess").Zeit == 1 &&
            ereignisse.Single(e => e.EventTyp == "beendet_schwester_prozess").Zeit == 3,
            "Behandlung startet erst nach Personalankunft und endet nach voller Behandlungsdauer");
        Sicher(ereignisse.Where(e => e.EventTyp is "geht_zur_schwester" or "startet_schwester_prozess")
            .All(e => e.PersonalId == "team_alpha" && e.ArbeitsplatzId == "S"),
            "Patientenereignisse enthalten die stabile Personal- und die reservierte Arbeitsplatz-ID");

        var kollegin = new PersonalDefinition("team_beta", "Schwester", new[] { "Schwester" });
        var knappEnv = new Simulation();
        var knapp = new PersonalRollenPool(knappEnv, new PersonalEinsatzplan(new[] { person, kollegin }, plaetze,
            new Dictionary<string, string> { [person.Id] = "R", [kollegin.Id] = "S" }, meterProSekunde: 1), 1);
        using (var erste = knapp.Anfordern("Schwester"))
        using (var zweite = knapp.Anfordern("Schwester"))
        {
            Sicher(erste.Person is not null && zweite.Person is null && knapp.FreiePersonalIds("Schwester").Count == 1,
                "Ohne freien Arbeitsplatz wird keine weitere Person aus den Idle Queues reserviert");
            knappEnv.Run(TimeSpan.FromMinutes(1.1));
            Sicher(zweite.Person is null, "Ein besetzter Arbeitsplatz bleibt bis zum Aufgabenende gebunden");
            erste.Dispose();
            Sicher(zweite.Person?.Id == "team_beta", "Freigabe bedient bereits wartende Aufgabe am frei gewordenen Platz");
        }

        PruefeFeierabend(plan);

        PruefeTageslauf();
        Console.WriteLine("DYNAMISCHES PERSONAL: BESTANDEN (Zustand, Wege, Raumreservierung, Ausweichwahl und echter Tageslauf)");
    }

    private static void PruefeFeierabend(PersonalEinsatzplan plan)
    {
        var eigenschaft = typeof(SimulationsDaten).Assembly.GetType("simSharpSimulation.SimulationKonfiguration", true)!
            .GetProperty("SIMULATIONSDAUER")!;
        double vorher = (double)eigenschaft.GetValue(null)!;
        eigenschaft.SetValue(null, 0.5);
        try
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
            Sicher(events.Any(e => e.EventTyp == "bricht_ab_wegen_feierabend_schwester" && e.Zeit == 0.5) &&
                events.All(e => e.EventTyp != "startet_schwester_prozess") &&
                pool.ZustaendeLesen(0.6).Single().Zustand == PersonalStatus.Unterwegs,
                "Feierabend bricht vor Personalankunft ab, ohne Behandlung oder Teleport");
            env.Run(TimeSpan.FromMinutes(0.5));
            Sicher(pool.ZustaendeLesen(1.1).Single().Zustand == PersonalStatus.Frei && pool.AnzahlWartend == 0,
                "Auch der abgebrochene Weg gibt Person und Platz nach Ankunft frei");

            var laeuftEnv = new Simulation();
            var laeuftPool = new PersonalRollenPool(laeuftEnv, plan, 2, 0.5);
            var laeuftDaten = new SimulationsDaten();
            var laeuftEvents = new List<SimulationLiveEvent>();
            laeuftDaten.LiveEventOccurred += laeuftEvents.Add;
            foreach (var (patient, rolle) in new[] { (1, "Rezeption"), (2, "Schwester") })
                laeuftEnv.Process(DynamischePersonalPhase.Durchlaufe(laeuftEnv, patient, rolle, laeuftPool,
                    PatientenTyp.Kurz, 0, true, TimeSpan.Zero, TimeSpan.Zero, 2, laeuftDaten,
                    new BehandlungsPhaseErgebnis(), new PrognoseRessourcenStatus(1)));
            laeuftEnv.Run(TimeSpan.FromMinutes(3));
            Sicher(laeuftEvents.Any(e => e.EventTyp == "beendet_rezeption" && e.Zeit == 2) &&
                laeuftEvents.All(e => e.EventTyp != "startet_schwester_prozess") && laeuftPool.AnzahlWartend == 0,
                "Begonnene Behandlung endet nach Feierabend; wartende Anfrage wird vollstaendig storniert");
        }
        finally { eigenschaft.SetValue(null, vorher); }
    }

    private static void PruefeTageslauf()
    {
        var vorlagen = PersonalKonfiguration.Laden().Personen;
        var aktiv = vorlagen.Where(p => new[] { "R1", "S1", "A1", "A2" }.Contains(p.Id)).ToArray();
        var plaetze = new[]
        {
            new PersonalArbeitsplatz("R1", "Rezeption", "Empfang", 0, 0),
            new PersonalArbeitsplatz("R2", "Rezeption", "Empfang", 2, 0),
            new PersonalArbeitsplatz("S1", "Schwester", "Vorbereitung", 10, 0),
            new PersonalArbeitsplatz("S2", "Schwester", "Vorbereitung", 12, 0),
            new PersonalArbeitsplatz("A1", "Arzt", "Arztzimmer1", 20, 0),
            new PersonalArbeitsplatz("A2", "Arzt", "Arztzimmer2", 30, 0)
        };
        var starts = aktiv.ToDictionary(p => p.Id, p => p.Id switch
        { "R1" => "R1", "S1" => "S1", "A1" => "A1", _ => "A2" });
        var plan = new PersonalEinsatzplan(aktiv, plaetze, starts);
        var events = new List<SimulationLiveEvent>();
        var lauf = OriginalSimulation.Vorbereiten(events.Add, plan);
        Sicher(lauf.Personalpool!.Anzahl == aktiv.Length && lauf.Personalpool.Anzahl < vorlagen.Count,
            "Eine weitere JSON-Vorlage stellt keine weitere Person ein");
        while (lauf.Umgebung.Peek() < lauf.Umgebung.StartDate + lauf.MaximaleDauer)
        {
            lauf.Umgebung.Step();
            double minute = (lauf.Umgebung.Now - lauf.Umgebung.StartDate).TotalMinutes;
            var snapshots = lauf.Personalpool.ZustaendeLesen(minute);
            var gebunden = snapshots.Where(p => p.Zustand != PersonalStatus.Frei).ToArray();
            Sicher(gebunden.Select(p => p.ZielId ?? p.StandortId).Distinct().Count() == gebunden.Length,
                "Arbeitsplatz waehrend Weg/Behandlung doppelt reserviert");
            var medizin = gebunden.Where(p => p.Aufgabe is "Arzt" or "Schwester").ToArray();
            Sicher(medizin.Select(p => plaetze.Single(a => a.Id == (p.ZielId ?? p.StandortId)).RaumId)
                .Distinct().Count() == medizin.Length, "Behandlungsraum doppelt reserviert");
            foreach (var p in snapshots)
            {
                Sicher(aktiv.Single(a => a.Id == p.Id).Qualifikationen.Contains(p.Rolle), "Unqualifizierte Aufgabe");
                foreach (string rolle in new[] { "Rezeption", "Schwester", "Arzt" })
                    Sicher(lauf.Personalpool.FreiePersonalIds(rolle).Contains(p.Id) ==
                        (p.Zustand == PersonalStatus.Frei && aktiv.Single(a => a.Id == p.Id).Qualifikationen.Contains(rolle)),
                        "Inkonsistente Idle Queue im echten Patientenablauf");
            }
        }
        Sicher(events.Any(e => e.EventTyp == "startet_rezeption" && e.PersonalId is not null) &&
            events.Any(e => e.EventTyp == "startet_schwester_prozess" && e.PersonalId is not null) &&
            events.Any(e => e.EventTyp == "startet_arzt_behandlung" && e.PersonalId is not null),
            "Alle drei Behandlungsphasen nutzen den gemeinsamen Pool");
        Sicher(lauf.Personalpool.ZustaendeLesen(lauf.MaximaleDauer.TotalMinutes).All(p => p.Zustand == PersonalStatus.Frei),
            "Am Tagesende sind alle Aufgaben freigegeben");
        var wiederholung = new List<SimulationLiveEvent>();
        var neu = OriginalSimulation.Vorbereiten(wiederholung.Add, plan);
        neu.Umgebung.Run(neu.MaximaleDauer);
        Sicher(events.SequenceEqual(wiederholung), "Neustart reproduziert Zeitpunkte, Personal- und Arbeitsplatzwahl mit gleichem Seed");
        Sicher(!ReferenceEquals(lauf.Personalpool, neu.Personalpool), "Neuer Lauf hat einen eigenen Pool");

        // Auch mehrere Tage desselben PatientenProzess teilen keinen Laufzeitzustand.
        var typ = typeof(SimulationsDaten).Assembly.GetType("simSharpSimulation.PatientenProzess", true)!;
        var prozess = Activator.CreateInstance(typ, OriginalSimulation.Seed, new SimulationsDaten(), plan)!;
        var tage = new List<PersonalRollenPool>();
        Func<Simulation, TimeSpan, Task> tag = (env, dauer) =>
        {
            tage.Add((PersonalRollenPool)typ.GetProperty("Personalpool")!.GetValue(prozess)!);
            return Task.CompletedTask;
        };
        ((Task)typ.GetMethod("FuehreAusAsync", BindingFlags.NonPublic | BindingFlags.Instance)!
            .Invoke(prozess, new object[] { 2, tag })!).GetAwaiter().GetResult();
        Sicher(tage.Count == 2 && !ReferenceEquals(tage[0], tage[1]) &&
            tage[1].ZustaendeLesen(0).All(p => p.Zustand == PersonalStatus.Frei),
            "Jeder Simulationstag erzeugt einen neuen freien Personalpool");
        PersonalpoolTests.Pruefe();
        BehandlungsprozessTests.Pruefe();
        FeierabendTests.Pruefe(PersonalrollenTestdaten.Standardplan());
        TageslaufTests.Pruefe();
        Console.WriteLine("DYNAMISCHES PERSONAL: BESTANDEN (Personalpool, Behandlung, Feierabend und Tageslauf)");
    }
}
