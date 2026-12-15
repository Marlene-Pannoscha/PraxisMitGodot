using simSharpSimulation;

internal static class TageslaufInvarianten
{
    public static void Pruefe(IReadOnlyList<SimulationLiveEvent> events)
    {
        PruefePatientenUndArbeitsplaetze(events);
        PruefeRessourcenauslastungUndProzesszaehler(events);
    }

    private static void PruefePatientenUndArbeitsplaetze(IReadOnlyList<SimulationLiveEvent> events)
    {
        var belegteArbeitsplaetze = new HashSet<string>();
        var arbeitsplatzVonPatient = new Dictionary<int, string>();
        var warteschlangen = new Dictionary<int, HashSet<string>>();
        var anzahlWartenderPatienten = 0;
        var behandlungen = new HashSet<int>();
        var entlassenePatienten = new HashSet<int>();
        var endgueltigAbgebrochenePatienten = new HashSet<int>();
        var letzteEreigniszeit = new Dictionary<int, double>();

        foreach (var ereignis in events.OrderBy(e => e.Zeit))
        {
            if (letzteEreigniszeit.TryGetValue(ereignis.PatientId, out double letzteZeit))
                PersonalrollenAssertions.Assert(ereignis.Zeit >= letzteZeit,
                    "Eine Behandlungsdauer oder Wegezeit ist nicht negativ");
            letzteEreigniszeit[ereignis.PatientId] = ereignis.Zeit;

            if (ereignis.EventTyp == "betritt_klinik")
            {
                entlassenePatienten.Remove(ereignis.PatientId);
                endgueltigAbgebrochenePatienten.Remove(ereignis.PatientId);
            }

            string? behandlungsrolle = PersonalrollenAssertions.RolleFuerBehandlungsbeginn(ereignis.EventTyp);
            string? beendeteRolle = PersonalrollenAssertions.RolleFuerBehandlungsende(ereignis.EventTyp);
            if (behandlungsrolle is not null)
            {
                PersonalrollenAssertions.Assert(!entlassenePatienten.Contains(ereignis.PatientId),
                    "Ein entlassener Patient beginnt ohne neuen Prozess keine Behandlung");
                PersonalrollenAssertions.Assert(!endgueltigAbgebrochenePatienten.Contains(ereignis.PatientId),
                    "Ein endgültig abgebrochener Patient wird nicht weiterhin behandelt");
                PersonalrollenAssertions.Assert(behandlungen.Add(ereignis.PatientId),
                    "Ein Patient wird nicht gleichzeitig von zwei Ressourcen behandelt");
                if (ereignis.ArbeitsplatzId is string platz)
                {
                    PersonalrollenAssertions.Assert(belegteArbeitsplaetze.Add(platz),
                        "Zwei Patienten belegen nicht gleichzeitig denselben Einzelbehandlungsplatz");
                    arbeitsplatzVonPatient[ereignis.PatientId] = platz;
                }
                if (PersonalrollenAssertions.WarteschlangeEntfernen(warteschlangen,
                    ereignis.PatientId, behandlungsrolle))
                    anzahlWartenderPatienten--;
                PersonalrollenAssertions.Assert(anzahlWartenderPatienten >= 0,
                    "Die Anzahl wartender Patienten wird nicht negativ");
                PersonalrollenAssertions.Assert(!warteschlangen.ContainsKey(ereignis.PatientId),
                    "Ein behandelter Patient bleibt nicht gleichzeitig als wartend erfasst");
            }

            if (beendeteRolle is not null)
            {
                PersonalrollenAssertions.Assert(behandlungen.Remove(ereignis.PatientId),
                    "Eine Behandlung endet nicht, bevor sie begonnen hat");
                if (arbeitsplatzVonPatient.Remove(ereignis.PatientId, out string? platz))
                    belegteArbeitsplaetze.Remove(platz);
            }

            if (ereignis.EventTyp == "verlaesst_klinik")
                entlassenePatienten.Add(ereignis.PatientId);
            if (ereignis.EventTyp == "prognose_abbruch")
                endgueltigAbgebrochenePatienten.Add(ereignis.PatientId);

            if (ereignis.EventTyp is "verlaesst_klinik" or "prognose_abbruch" &&
                warteschlangen.Remove(ereignis.PatientId))
                anzahlWartenderPatienten--;

            string? neueWarteschlange = ereignis.EventTyp switch
            {
                "betritt_rezeption_warteschlange" => "Rezeption",
                "betritt_wartezimmer_schwester" or "betritt_schwester_warteschlange" => "Schwester",
                "betritt_wartezimmer_fuer_arzt" or "betritt_arzt_warteschlange" => "Arzt",
                _ => null
            };
            if (neueWarteschlange is null) continue;
            if (!warteschlangen.TryGetValue(ereignis.PatientId, out var patientenWarteschlangen))
                warteschlangen[ereignis.PatientId] = patientenWarteschlangen = new HashSet<string>();
            // Wartezimmer und Warteschlange koennen fuer dieselbe Station protokolliert werden.
            PersonalrollenAssertions.Assert(patientenWarteschlangen.Count == 0 ||
                patientenWarteschlangen.Contains(neueWarteschlange),
                "Ein Patient befindet sich nicht gleichzeitig in zwei Warteschlangen");
            if (patientenWarteschlangen.Add(neueWarteschlange))
                anzahlWartenderPatienten++;
            PersonalrollenAssertions.Assert(anzahlWartenderPatienten >= 0,
                "Die Anzahl wartender Patienten wird nicht negativ");
        }
    }

    private static void PruefeRessourcenauslastungUndProzesszaehler(IReadOnlyList<SimulationLiveEvent> events)
    {
        var kapazitaeten = events
            .Select(e => (Rolle: PersonalrollenAssertions.RolleFuerBehandlungsbeginn(e.EventTyp),
                Arbeitsplatz: e.ArbeitsplatzId))
            .Where(e => e.Rolle is not null && e.Arbeitsplatz is not null)
            .GroupBy(e => e.Rolle!)
            .ToDictionary(g => g.Key, g => g.Select(e => e.Arbeitsplatz!).Distinct().Count());
        var aktiveBehandlungen = new Dictionary<string, int>();
        int gestarteteProzesse = 0;
        int abgeschlosseneProzesse = 0;

        foreach (var ereignis in events.OrderBy(e => e.Zeit))
        {
            if (ereignis.EventTyp == "betritt_klinik") gestarteteProzesse++;
            if (ereignis.EventTyp == "verlaesst_klinik") abgeschlosseneProzesse++;
            PersonalrollenAssertions.Assert(abgeschlosseneProzesse <= gestarteteProzesse,
                "Abgeschlossene Patientenprozesse übersteigen nicht die gestarteten Prozesse");

            string? rolle = PersonalrollenAssertions.RolleFuerBehandlungsereignis(ereignis.EventTyp);
            if (rolle is null) continue;
            aktiveBehandlungen.TryGetValue(rolle, out int aktiv);
            aktiv += PersonalrollenAssertions.RolleFuerBehandlungsbeginn(ereignis.EventTyp) is not null ? 1 : -1;
            aktiveBehandlungen[rolle] = aktiv;
            int kapazitaet = kapazitaeten.GetValueOrDefault(rolle, 1);
            double auslastung = aktiv * 100.0 / kapazitaet;
            PersonalrollenAssertions.Assert(auslastung is >= 0 and <= 100,
                "Die Ressourcenauslastung liegt zwischen 0 und 100 Prozent");
        }
    }
}
