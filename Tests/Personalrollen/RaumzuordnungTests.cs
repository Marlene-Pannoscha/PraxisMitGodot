using simSharpSimulation;
using SimSharp;

internal static class RaumzuordnungTests
{
    private static void Sicher(bool wert, string text)
    {
        if (!wert) throw new InvalidOperationException(text);
    }

    public static void Pruefe()
    {
        // Auch eine im Personalfenster abweichend gewaehlt Start-Einsatzrolle
        // bleibt fuer beide Vergleichsvarianten derselbe physische Ausgangsort.
        var flex = new PersonalDefinition("flex", "Arzt", new[] { "Arzt", "Schwester" });
        var startplaetze = new[] { new PersonalArbeitsplatz("A", "Arzt", "A", 0, 0),
            new PersonalArbeitsplatz("S", "Schwester", "S", 60, 0) };
        var ohne = new PersonalRollenPool(new Simulation(), new PersonalEinsatzplan(new[] { flex }, startplaetze,
            new Dictionary<string, string> { ["flex"] = "S" }, rollenwechselErlaubt: false), 42);
        Sicher(ohne.FreiePersonalIds("Schwester").Count == 0 && ohne.FreiePersonalIds("Arzt").Count == 1,
            "Ohne Rollenwechsel bleibt eine abweichend gestartete Person ausschliesslich ihrer Stammrolle verfuegbar");
        foreach (string rolle in new[] { "Arzt", "Schwester" })
        {
            var personen = new[] {
                new PersonalDefinition("eins", rolle, new[] { rolle }),
                new PersonalDefinition("zwei", rolle, new[] { rolle }) };
            var plaetze = new[] {
                new PersonalArbeitsplatz("P1", rolle, "Raum1", 0, 0),
                new PersonalArbeitsplatz("P2", rolle, "Raum2", 60, 0),
                new PersonalArbeitsplatz("P3", rolle, "Raum1", 2, 0) };
            var starts = new Dictionary<string, string> { ["eins"] = "P1", ["zwei"] = "P2" };
            for (int seed = 0; seed < 16; seed++)
            {
                var pool = new PersonalRollenPool(new Simulation(), new(personen, plaetze, starts), seed);
                using var erste = pool.Anfordern(rolle);
                Sicher(erste.Person?.Id == "eins" && erste.Arbeitsplatz?.Id == "P1",
                    rolle + ": Eigener Arbeitsplatz hat Vorrang vor Zufallswahl");
                Sicher(!pool.FreieArbeitsplatzIds(rolle).Contains("P3"),
                    rolle + ": Zweiter Tisch im reservierten Raum ist ebenfalls gesperrt");
                using var zweite = pool.Anfordern(rolle);
                Sicher(zweite.Person?.Id == "zwei" && zweite.Arbeitsplatz?.Id == "P2",
                    rolle + ": Beide Personen nutzen unterschiedliche eigene Raeume");
            }

            // Zwei Startplaetze in nur einem Behandlungsraum erhoehen dessen Kapazitaet nicht.
            var env = new Simulation();
            var einRaum = plaetze.Where(p => p.RaumId == "Raum1").ToArray();
            var eng = new PersonalRollenPool(env, new(personen, einRaum,
                new Dictionary<string, string> { ["eins"] = "P1", ["zwei"] = "P3" }), 42);
            using var aktiv = eng.Anfordern(rolle);
            using var wartend = eng.Anfordern(rolle);
            Sicher(wartend.Person is null && !eng.IstVerfuegbar(rolle) && eng.FreieArbeitsplatzIds(rolle).Count == 0,
                rolle + ": Bei belegtem einzigen Raum wartet die zweite Aufgabe");
            aktiv.Dispose();
            Sicher(wartend.Person?.Id == "zwei" && wartend.Arbeitsplatz?.Id == "P3",
                rolle + ": Nach Freigabe startet die wartende Person an ihrem eigenen Platz");

            PruefeAusweichraum(rolle);
        }
        Console.WriteLine("RAUMZUORDNUNG: BESTANDEN (eigener Platz, Ausweichraum, exklusive Raumreservierung)");
    }

    private static void PruefeAusweichraum(string rolle)
    {
        var personen = new[] {
            new PersonalDefinition("eigentuemer", rolle, new[] { rolle, "Rezeption" }),
            new PersonalDefinition("aushilfe", rolle, new[] { rolle, "Rezeption" }) };
        // Beide koennen aushelfen; der eigene Platz der Aushilfe liegt im Empfang.
        // Die zwei Behandlungsplaetze erlauben eine echte Ausweichentscheidung.
        var plaetze = new[] {
            new PersonalArbeitsplatz("eigen", rolle, "Raum1", 0, 0),
            new PersonalArbeitsplatz("ausweich", rolle, "Raum2", 60, 0),
            new PersonalArbeitsplatz("empfang", "Rezeption", "Empfang", 0, 60) };
        bool ausgewichen = false;
        for (int seed = 0; seed < 16; seed++)
        {
            var env = new Simulation();
            var pool = new PersonalRollenPool(env, new(personen, plaetze,
                new Dictionary<string, string> { ["eigentuemer"] = "eigen", ["aushilfe"] = "empfang" },
                meterProSekunde: 1), seed);
            using var empfang = pool.Anfordern("Rezeption");
            Sicher(empfang.Person?.Id == "eigentuemer", "Eigentuemer hilft zunaechst im Empfang aus");
            using var besetzt = pool.Anfordern(rolle);
            if (besetzt.Arbeitsplatz?.Id != "eigen") continue;
            // Reise zum Empfang wirklich abschliessen, bevor die Person freigegeben wird.
            env.Run(TimeSpan.FromMinutes(2));
            empfang.Dispose();
            using var ersatz = pool.Anfordern(rolle);
            Sicher(ersatz.Person?.Id == "eigentuemer" && ersatz.Arbeitsplatz?.Id == "ausweich",
                rolle + ": Belegter eigener Raum fuehrt in einen anderen freien Raum");
            var unterwegs = pool.ZustaendeLesen(2).Single(p => p.Id == "eigentuemer");
            Sicher(unterwegs.Zustand == PersonalStatus.Unterwegs && unterwegs.StandortId == "empfang" &&
                unterwegs.ZielId == "ausweich" && unterwegs.AnkunftMinute > unterwegs.AbfahrtMinute,
                rolle + ": Der Ausweichweg wird mit echter Dauer modelliert");
            Sicher(pool.FreieArbeitsplatzIds(rolle).Count == 0,
                rolle + ": Auch der Ausweichraum ist schon auf dem Weg reserviert");
            ausgewichen = true;
            break;
        }
        Sicher(ausgewichen, rolle + ": Ausweichfall wurde tatsaechlich ausgefuehrt");
    }
}
