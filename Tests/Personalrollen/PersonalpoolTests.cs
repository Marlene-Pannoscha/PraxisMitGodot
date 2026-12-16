using simSharpSimulation;
using SimSharp;

internal static class PersonalpoolTests
{
    public static void Pruefe()
    {
        var person = new PersonalDefinition("team_alpha", "Rezeption", new[] { "Rezeption", "Schwester" });
        var plaetze = new[]
        {
            new PersonalArbeitsplatz("R", "Rezeption", "Empfang", 0, 0),
            new PersonalArbeitsplatz("S", "Schwester", "Vorbereitung", 60, 0)
        };
        var plan = new PersonalEinsatzplan(new[] { person }, plaetze,
            new Dictionary<string, string> { [person.Id] = "R" }, meterProSekunde: 1);
        var env = new Simulation();
        var pool = new PersonalRollenPool(env, plan, 42);
        var auftrag = pool.Anfordern("Schwester", patientId: 7);
        PersonalrollenAssertions.Assert(auftrag.Person?.Id == person.Id && pool.FreiePersonalIds("Rezeption").Count == 0,
            "Qualifikationen entscheiden über den Einsatz");

        env.Run(TimeSpan.FromMinutes(0.5));
        var unterwegs = pool.ZustaendeLesen(0.5).Single();
        PersonalrollenAssertions.Assert(unterwegs.Zustand == PersonalStatus.Unterwegs && Math.Abs(unterwegs.X - 30) < 1e-8 &&
            unterwegs.StandortId == "R" && unterwegs.ZielId == "S" && unterwegs.PatientId == 7,
            "Standort, Ziel, Aufgabe und halbe Wegstrecke werden modelliert");

        auftrag.Dispose();
        PersonalrollenAssertions.Assert(pool.FreiePersonalIds("Schwester").Count == 0 &&
            pool.FreieArbeitsplatzIds("Schwester").Count == 0,
            "Abbruch während eines Weges gibt Person und Platz nicht vorzeitig frei");
        env.Run(TimeSpan.FromMinutes(0.6));
        var frei = pool.ZustaendeLesen(1.1).Single();
        PersonalrollenAssertions.Assert(frei.Zustand == PersonalStatus.Frei && frei.StandortId == "S" &&
            frei.PatientId is null && pool.FreieArbeitsplatzIds("Schwester").Count == 1,
            "Nach Ankunft wird die abgebrochene Reservierung freigegeben");
        env.Run(TimeSpan.FromMinutes(1));
        PersonalrollenAssertions.Assert(pool.ZustaendeLesen(2).Single().StandortId == "S",
            "Freies Personal bleibt ohne neue Aufgabe am Standort");

        var gesehen = new HashSet<string>();
        var zweiPlaetze = new[] { plaetze[0], plaetze[1],
            new PersonalArbeitsplatz("S2", "Schwester", "Vorbereitung", 120, 0) };
        for (int seed = 0; seed < 16; seed++)
        {
            var zufall = new PersonalRollenPool(new Simulation(),
                new PersonalEinsatzplan(new[] { person }, zweiPlaetze,
                    new Dictionary<string, string> { [person.Id] = "R" }), seed);
            using var anfrage = zufall.Anfordern("Schwester");
            gesehen.Add(anfrage.Arbeitsplatz!.Id);
        }
        PersonalrollenAssertions.Assert(gesehen.SetEquals(new[] { "S", "S2" }),
            "Die Arbeitsplatzwahl ist zufällig statt an eine Person gebunden");

        PruefePersonalExklusivitaet();
    }

    private static void PruefePersonalExklusivitaet()
    {
        var schwester = new PersonalDefinition("schwester_1", "Schwester", new[] { "Schwester", "Rezeption" });
        var plaetze = new[]
        {
            new PersonalArbeitsplatz("R1", "Rezeption", "Empfang", 0, 0),
            new PersonalArbeitsplatz("S1", "Schwester", "Vorbereitung", 1, 0)
        };
        var plan = new PersonalEinsatzplan(new[] { schwester }, plaetze,
            new Dictionary<string, string> { [schwester.Id] = "R1" });
        var pool = new PersonalRollenPool(new Simulation(), plan, 4);
        using var rezeption = pool.Anfordern("Rezeption", patientId: 201);
        using var schwesterAufgabe = pool.Anfordern("Schwester", patientId: 202);
        var zustand = pool.ZustaendeLesen(0).Single();

        PersonalrollenAssertions.Assert(rezeption.Person?.Id == schwester.Id && schwesterAufgabe.Person is null,
            "Eine Schwester arbeitet nicht gleichzeitig an Rezeption und im Schwesternzimmer");
        PersonalrollenAssertions.Assert(pool.FreiePersonalIds("Rezeption").Count == 0 &&
            pool.FreiePersonalIds("Schwester").Count == 0 && zustand.Zustand != PersonalStatus.Frei,
            "Eine Person ist nicht gleichzeitig frei und beschäftigt");
    }
}
