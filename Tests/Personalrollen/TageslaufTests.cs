using System.Reflection;
using Praxis.Visualisierung.Anbindung;
using simSharpSimulation;
using SimSharp;

internal static class TageslaufTests
{
    public static void Pruefe()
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

        PersonalrollenAssertions.Assert(lauf.Personalpool!.Anzahl == aktiv.Length &&
            lauf.Personalpool.Anzahl < vorlagen.Count,
            "Eine weitere JSON-Vorlage stellt keine weitere Person ein");
        PruefeLaufzustand(lauf);
        TageslaufInvarianten.Pruefe(events);

        PersonalrollenAssertions.Assert(events.Any(e => e.EventTyp == "startet_rezeption" && e.PersonalId is not null) &&
            events.Any(e => e.EventTyp == "startet_schwester_prozess" && e.PersonalId is not null) &&
            events.Any(e => e.EventTyp == "startet_arzt_behandlung" && e.PersonalId is not null),
            "Alle drei Behandlungsphasen nutzen den gemeinsamen Pool");
        PersonalrollenAssertions.Assert(lauf.Personalpool.ZustaendeLesen(lauf.MaximaleDauer.TotalMinutes)
            .All(p => p.Zustand == PersonalStatus.Frei),
            "Am Tagesende sind alle Aufgaben freigegeben");

        var wiederholung = new List<SimulationLiveEvent>();
        var neu = OriginalSimulation.Vorbereiten(wiederholung.Add, plan);
        neu.Umgebung.Run(neu.MaximaleDauer);
        PersonalrollenAssertions.Assert(events.SequenceEqual(wiederholung),
            "Neustart reproduziert Zeitpunkte, Personal- und Arbeitsplatzwahl mit gleichem Seed");
        PersonalrollenAssertions.Assert(!ReferenceEquals(lauf.Personalpool, neu.Personalpool),
            "Neuer Lauf hat einen eigenen Pool");
        PruefeMehrereTage(plan);
        PruefeFehlererkennung(plan, false);
        PruefeFehlererkennung(plan, true);
    }

    private static void PruefeFehlererkennung(PersonalEinsatzplan plan, bool schnelllauf)
    {
        var lauf = OriginalSimulation.Vorbereiten(_ => { }, plan);
        // Eine verwaiste Reservierung ist ueber die regulaere API nicht erzeugbar.
        var feld = typeof(PersonalRollenPool).GetField("belegtePlaetze",
            BindingFlags.NonPublic | BindingFlags.Instance)!;
        ((HashSet<string>)feld.GetValue(lauf.Personalpool)!).Add("Testplatz");
        void Ausfuehren()
        {
            if (schnelllauf)
            {
                lauf.Umgebung.Timeout(TimeSpan.FromSeconds(1));
                lauf.Umgebung.Run(TimeSpan.FromMinutes(1));
            }
            else lauf.Umgebung.Step();
        }

        var tag = (TagesSimulation)lauf.Umgebung;
        PersonalrollenAssertions.Assert(lauf.Diagnose.AssertionsAktiv == DiagnoseBeobachter.AssertionsStandard,
            "Neuer Tag verwendet die Standardkonfiguration");
        int schritte = 0;
        void Zaehlen(TagesSimulation _) => schritte++;
        tag.SchrittAbgeschlossen += Zaehlen;
        lauf.Diagnose.AssertionsAktiv = true;
        lauf.Diagnose.AssertionsAktiv = true;
        lauf.Diagnose.AssertionsAktiv = false;
        Ausfuehren();
        PersonalrollenAssertions.Assert(schnelllauf ? schritte > 0 : schritte == 1,
            "Andere Beobachter bleiben bei deaktivierten Assertions aktiv");
        tag.SchrittAbgeschlossen -= Zaehlen;
        int vorher = schritte;
        lauf.Diagnose.PruefungenSetzen(false, true, true);
        lauf.Diagnose.AssertionsAktiv = true;
        Ausfuehren();
        PersonalrollenAssertions.Assert(lauf.Diagnose.GepruefteSchritte > 0 && lauf.Diagnose.Verletzungen == 0,
            "Abgeschaltete Platzprüfung ignoriert Testreservierung");
        lauf.Diagnose.PruefungenSetzen(true, false, false);
        lauf.Diagnose.BeiVerletzungStoppen = false;
        var meldungen = new List<string>();
        lauf.Diagnose.Protokoll = meldungen.Add;
        Ausfuehren();
        PersonalrollenAssertions.Assert(lauf.Diagnose.Verletzungen > 0 && lauf.Diagnose.Verletzungen == meldungen.Count,
            "Ohne Pause werden Verletzungen protokolliert und gezählt");
        lauf.Diagnose.BeiVerletzungStoppen = true;
        int weitereMeldungen = 0;
        tag.SchrittAbgeschlossen += _ => weitereMeldungen++;
        try
        {
            Ausfuehren();
        }
        catch (InvalidOperationException ex) when (ex.Message.Contains("Arbeitsplatzbelegung"))
        {
            PersonalrollenAssertions.Assert(schritte == vorher, "Abgemeldeter Beobachter bleibt inaktiv");
            PersonalrollenAssertions.Assert(weitereMeldungen == 1,
                "Später angemeldete Beobachter erhalten auch den fehlerhaften Schritt");
            return;
        }
        throw new InvalidOperationException($"Verwaiste Reservierung unerkannt (Schnelllauf={schnelllauf}).");
    }

    private static void PruefeLaufzustand(OriginalLauf lauf)
    {
        while (lauf.Umgebung.Peek() < lauf.Umgebung.StartDate + lauf.MaximaleDauer)
        {
            lauf.Umgebung.Step();
            lauf.Personalpool!.PruefeInvarianten();
        }
    }

    private static void PruefeMehrereTage(PersonalEinsatzplan plan)
    {
        var typ = typeof(SimulationsDaten).Assembly.GetType("simSharpSimulation.PatientenProzess", true)!;
        var prozess = Activator.CreateInstance(typ, OriginalSimulation.Seed, new SimulationsDaten(), plan)!;
        var tage = new List<PersonalRollenPool>();
        Func<Simulation, TimeSpan, Task> tag = (_, _) =>
        {
            tage.Add((PersonalRollenPool)typ.GetProperty("Personalpool")!.GetValue(prozess)!);
            return Task.CompletedTask;
        };
        ((Task)typ.GetMethod("FuehreAusAsync", BindingFlags.NonPublic | BindingFlags.Instance)!
            .Invoke(prozess, new object[] { 2, tag })!).GetAwaiter().GetResult();
        PersonalrollenAssertions.Assert(tage.Count == 2 && !ReferenceEquals(tage[0], tage[1]) &&
            tage[1].ZustaendeLesen(0).All(p => p.Zustand == PersonalStatus.Frei),
            "Jeder Simulationstag erzeugt einen neuen freien Personalpool");
    }
}
