using Godot;
using Praxis.Visualisierung.Anbindung;
using PraxisSimulation.Core;
using simSharpSimulation;
using GArray = Godot.Collections.Array<Godot.Collections.Dictionary>;
using GDictionary = Godot.Collections.Dictionary;

// Führt die Originalsimulation im Godot-Prozess aus. Keine Netzwerk- oder Dateischnittstelle.
public partial class OfflineSimulationBridge : Node
{
    [Signal] public delegate void ZustandGeaendertEventHandler(GDictionary zustand);
    [Signal] public delegate void EreignisAufgetretenEventHandler(GDictionary ereignis);

    private const double MinutenProSekunde = 8.0;
    private readonly GArray ereignisse = new();
    private readonly GDictionary personalzahlen = new();
    private readonly GDictionary standardPersonalzahlen = new();
    private readonly OfflineSimulationsuhr uhr = new(MinutenProSekunde);
    private SimulationLiveEvent[] plan = [];
    private OriginalLauf? modell;
    private GArray? schnelllaufEreignisse;
    private StationsAuswertung.Lauf stationslauf = new();
    private double dauer = 480;
    private double oeffnungsdauer = 480;
    private int lauf;
    private bool abgeschlossen;
    private string status = "Offline: nicht geladen";
    private int[]? layoutAnzahlen;
    private double[]? layoutFlaechen;
    // ROLLENWECHSEL - Die vollstaendige Besetzung und Layoutwege fuer den Offline-Lauf.
    // Reset verwendet denselben unveraenderlichen Plan und erzeugt neue Laufzeitzustaende.
    private PersonalEinsatzplan? personalEinsatzplan;
    private bool assertionsAktiv = DiagnoseBeobachter.AssertionsStandard;
    private bool arbeitsplaetzePruefen = true, qualifikationenPruefen = true, warteschlangenPruefen = true;
    private bool beiVerletzungPausieren = true, protokollieren;

    public GDictionary DiagnoseLesen()
    {
        var tag = modell?.Diagnose;
        return new()
        {
            ["aktiv"] = assertionsAktiv, ["plaetze"] = arbeitsplaetzePruefen,
            ["rollen"] = qualifikationenPruefen, ["listen"] = warteschlangenPruefen,
            ["pause"] = beiVerletzungPausieren, ["log"] = protokollieren,
            ["schritte"] = tag?.GepruefteSchritte ?? 0, ["fehler"] = tag?.Verletzungen ?? 0,
            ["meldung"] = tag?.LetzteVerletzung ?? ""
        };
    }

    public void DiagnoseSetzen(bool plaetze, bool rollen, bool listen, bool pause, bool log)
    {
        arbeitsplaetzePruefen = plaetze;
        qualifikationenPruefen = rollen;
        warteschlangenPruefen = listen;
        beiVerletzungPausieren = pause;
        protokollieren = log;
        if (modell?.Diagnose is { } tag) DiagnoseAnwenden(tag);
    }

    private void DiagnoseAnwenden(DiagnoseBeobachter tag)
    {
        tag.AssertionsAktiv = assertionsAktiv;
        tag.PruefungenSetzen(arbeitsplaetzePruefen, qualifikationenPruefen, warteschlangenPruefen);
        tag.BeiVerletzungStoppen = beiVerletzungPausieren;
        tag.Protokoll = protokollieren ? text => GD.Print("[Diagnose] ", text) : null;
    }

    public bool AssertionsAktivLesen() => assertionsAktiv;

    public void AssertionsSetzen(bool aktiv)
    {
        assertionsAktiv = aktiv;
        if (modell?.Diagnose is { } tag) tag.AssertionsAktiv = aktiv;
    }

    private OriginalLauf LaufVorbereiten(Action<SimulationLiveEvent> empfangen)
    {
        var tag = OriginalSimulation.Vorbereiten(empfangen, personalEinsatzplan);
        DiagnoseAnwenden(tag.Diagnose);
        return tag;
    }

    public void LayoutKonfigurationSetzen(int aerzte, int schwestern, int rezeptionen,
        double arztFlaeche, double schwesterFlaeche, double wartezimmerFlaeche)
    {
        layoutAnzahlen = [aerzte, schwestern, rezeptionen];
        layoutFlaechen = [arztFlaeche, schwesterFlaeche, wartezimmerFlaeche];
    }

    public string Laden()
    {
        try
        {
            // Simulationswerte beim Laden einlesen. Nach Aenderungen an den Quell-JSONs
            // neu bauen (JSONs werden ins Ausgabeverzeichnis kopiert) und die Anwendung neu starten.
            personalEinsatzplan = null;
            OriginalSimulation.KonfigurationLaden();
            if (layoutAnzahlen is not null && layoutFlaechen is not null)
                OriginalSimulation.LayoutKonfigurationAnwenden(layoutAnzahlen[0], layoutAnzahlen[1], layoutAnzahlen[2],
                    layoutFlaechen[0], layoutFlaechen[1], layoutFlaechen[2]);
            personalzahlen.Clear();
            standardPersonalzahlen.Clear();
            foreach (var (rolle, anzahl) in OriginalSimulation.PersonalzahlenLesen())
            {
                personalzahlen[rolle] = anzahl;
                standardPersonalzahlen[rolle] = anzahl;
            }
            oeffnungsdauer = OriginalSimulation.Oeffnungsdauer;
            DarstellungsplanVorbereiten();
            return "";
        }
        catch (Exception ex)
        {
            GD.PushError(ex.ToString());
            return ex.Message;
        }
    }

    private void NeuesModell()
    {
        // Auch Reset verwendet die bereits geladenen Konfigurationswerte; kein erneutes JSON-Laden.
        if (schnelllaufEreignisse is not null)
        {
            DarstellungsplanVorbereiten();
            return;
        }
        ModellUebernehmen(LaufVorbereiten(EreignisEmpfangen));
    }

    // Vorschau und echter Lauf werden mit gleichen Daten und gleichem Seed vorbereitet.
    // Der Vorlauf dient der Darstellung/Pruefung; der echte Lauf verarbeitet eigene SimSharp-Ereignisse.
    private void DarstellungsplanVorbereiten()
    {
        // Erst beide Laeufe erfolgreich vorbereiten, dann den bisherigen Lauf ersetzen.
        var vorschauEreignisse = new List<SimulationLiveEvent>();
        var vorschau = LaufVorbereiten(vorschauEreignisse.Add);
        vorschau.Umgebung.Run(vorschau.MaximaleDauer);
        var neuesModell = LaufVorbereiten(EreignisEmpfangen);
        plan = vorschauEreignisse.ToArray();
        ModellUebernehmen(neuesModell);
    }

    private void ModellUebernehmen(OriginalLauf neuesModell)
    {
        modell = neuesModell;
        dauer = modell.MaximaleDauer.TotalMinutes;
        oeffnungsdauer = OriginalSimulation.Oeffnungsdauer;
        ereignisse.Clear();
        schnelllaufEreignisse = null;
        stationslauf = new();
        uhr.Zuruecksetzen();
        abgeschlossen = false;
        lauf++;
        status = "Offline: SimSharp bereit";
    }

    private void EreignisEmpfangen(SimulationLiveEvent ev)
    {
        // Der Kern bestimmt Patient-ID, Zeitpunkt und Ereignistyp. Godot erfindet keine Ankuenfte.
        int index = ereignisse.Count;
        if (index >= plan.Length || plan[index] != ev)
            throw new InvalidOperationException($"SimSharp-Lauf weicht bei Ereignis {index + 1} vom Vorlauf ab.");
        stationslauf.Erfassen(new(ev.Zeit, ev.EventTyp, ev.PatientId));
        var (arztId, schwesterId) = Personalziel(index, ev);
        var daten = new GDictionary
        {
            ["zeit"] = ev.Zeit,
            ["eventTyp"] = ev.EventTyp,
            ["vonZustand"] = ev.VonZustand,
            ["zuZustand"] = ev.ZuZustand,
            ["patientId"] = ev.PatientId,
            ["arztId"] = arztId,
            ["schwesterId"] = schwesterId,
            ["personalId"] = ev.PersonalId ?? "",
            ["personalRolle"] = ev.PersonalRolle ?? "",
            ["arbeitsplatzId"] = ev.ArbeitsplatzId ?? "",
            ["bewegungsdauerMinuten"] = Bewegungsdauer(index, ev)
        };
        ereignisse.Add(daten);
        // Main.gd empfaengt dieses Signal in _simulation_ereignis und aktualisiert die Figuren.
        // Personalzahlen und Raumgrundrisse werden mit diesem Patientensignal nicht uebertragen.
        EmitSignal(SignalName.EreignisAufgetreten, daten);
    }

    private (int ArztId, int SchwesterId) Personalziel(int index, SimulationLiveEvent ev)
    {
        // Der unveraenderte Kern nennt die bereits reservierte Person erst beim
        // Behandlungsbeginn. Der deterministische Vorlauf liefert dieselbe ID schon
        // fuer Hinweg und Ankunft, damit die Figur direkt den richtigen Raum erreicht.
        bool arzt = ev.EventTyp is "geht_zum_arzt" or "betritt_arztzimmer" or "verlaesst_wartezimmer_fuer_arzt";
        bool schwester = ev.EventTyp is "geht_zur_schwester" or "betritt_schwesterzimmer";
        int arztId = ev.ArztId ?? 0;
        int schwesterId = ev.SchwesterId ?? 0;
        if ((!arzt || arztId > 0) && (!schwester || schwesterId > 0))
            return (arztId, schwesterId);
        for (int i = index + 1; i < plan.Length; i++)
        {
            var naechstes = plan[i];
            if (naechstes.PatientId != ev.PatientId) continue;
            if (arzt && naechstes.EventTyp == "startet_arzt_behandlung")
                return (naechstes.ArztId ?? arztId, schwesterId);
            if (schwester && naechstes.EventTyp == "startet_schwester_prozess")
                return (arztId, naechstes.SchwesterId ?? schwesterId);
            // Nur die unmittelbar folgende Behandlung dieses Patienten verwenden.
            if (naechstes.EventTyp.StartsWith("geht_") && !(arzt && naechstes.EventTyp == "geht_zum_arzt")
                || naechstes.EventTyp == "verlaesst_klinik")
                break;
        }
        return (arztId, schwesterId);
    }

    private double Bewegungsdauer(int index, SimulationLiveEvent ev)
    {
        string? ankunft = ev.EventTyp switch
        {
            "geht_zur_rezeption" or "geht_nach_arzt_zur_rezeption" => "betritt_rezeption_warteschlange",
            "geht_ins_wartezimmer_schwester" => "betritt_wartezimmer_schwester",
            "geht_zur_schwester" => "betritt_schwesterzimmer",
            "geht_ins_wartezimmer_fuer_arzt" => "betritt_wartezimmer_fuer_arzt",
            "geht_zum_arzt" => "betritt_arztzimmer",
            "geht_zum_ausgang" or "verlaesst_nach_arzt_ohne_rezeption" => "verlaesst_klinik",
            _ => null
        };
        if (ankunft is null) return 0;
        for (int i = index + 1; i < plan.Length; i++)
        {
            var naechstes = plan[i];
            if (naechstes.PatientId != ev.PatientId) continue;
            if (naechstes.EventTyp == ankunft)
                return Math.Max(0, naechstes.Zeit - ev.Zeit);
            if (naechstes.EventTyp.StartsWith("geht_") || naechstes.EventTyp.StartsWith("verlaesst_"))
                break;
        }
        return 0;
    }

    public void Initialisieren() => ZustandMelden();

    // Dieselbe Momentaufnahme fuer Figurenaufbau und Reset; Aufrufer erhalten eine Kopie.
    public GDictionary PersonalzahlenLesen() => personalzahlen.Duplicate();

    public GDictionary PersonalStandardwerteLesen() => standardPersonalzahlen.Duplicate();

    // Vollstaendige Eingabe: Die Liste enthaelt nur tatsaechlich eingestellte Personen.
    // Entwurf uebernehmen: Godot-Dictionaries in reine Kernobjekte umwandeln, validieren
    // und erst nach erfolgreicher Vorbereitung anwenden. Ein Fehler behaelt die alte Besetzung.
    // individuell und modell sind UI-/Speicherinformationen; der Kern braucht ID, Stammrolle und Qualifikationen.
    public string PersonalEinsatzplanAnwenden(GArray eingestellte, GArray arbeitsplaetze, GArray startplaetze, GArray wege)
    {
        if (modell is null) return "Die Offline-Simulation ist nicht geladen.";
        var bisher = OriginalSimulation.PersonalzahlenLesen();
        var alterPlan = personalEinsatzplan;
        try
        {
            // Nur diese ausdruecklich eingestellten Personen erzeugen Laufzeitobjekte.
            // Die groessere Vorlagenliste aus personal.json wird nicht zusaetzlich eingestellt.
            var personen = eingestellte.Select(p => new PersonalDefinition(p["id"].AsString(),
                p["stammrolle"].AsString(), p["qualifikationen"].AsGodotArray().Select(r => r.AsString()))).ToArray();
            var plaetze = arbeitsplaetze.Select(p => new PersonalArbeitsplatz(p["id"].AsString(),
                p["qualifikation"].AsString(), p["raum_id"].AsString(),
                p["position"].AsGodotArray()[0].AsDouble(), p["position"].AsGodotArray()[1].AsDouble())).ToArray();
            var starts = startplaetze.ToDictionary(p => p["personal_id"].AsString(), p => p["arbeitsplatz_id"].AsString());
            var laufwege = wege.Select(w => new PersonalWeg(w["von"].AsString(), w["nach"].AsString(),
                w["punkte"].AsGodotArray().Select(p => new PersonalWegpunkt(p.AsVector2().X, p.AsVector2().Y)).ToArray())).ToArray();
            var neu = new PersonalEinsatzplan(personen, plaetze, starts, laufwege);
            foreach (string rolle in new[] { "Rezeption", "Schwester", "Arzt" })
                if (!personen.Any(p => p.Qualifikationen.Contains(rolle)) || !plaetze.Any(p => p.Rolle == rolle))
                    throw new ArgumentException("Personal oder Arbeitsplatz fuer " + rolle + " fehlt.");
            // Jede Person genau einmal nach Stammrolle zaehlen. Die Zahlen sind keine gleichzeitige
            // Kapazitaetsgarantie: Wer gerade eine andere Rolle bedient, fehlt fuer seine Stammaufgabe.
            var zahlen = new[] { "Rezeption", "Schwester", "Arzt" }.ToDictionary(r => r, r => personen.Count(p => p.Stammrolle == r));
            OriginalSimulation.PersonalzahlenSetzen(zahlen);
            personalEinsatzplan = neu;
            DarstellungsplanVorbereiten();
            foreach (var (rolle, anzahl) in zahlen) personalzahlen[rolle] = anzahl;
            return "";
        }
        catch (Exception ex)
        {
            personalEinsatzplan = alterPlan;
            OriginalSimulation.PersonalzahlenSetzen(bisher);
            return "Personaleinsatz konnte nicht vorbereitet werden: " + ex.Message;
        }
    }

    // Lesende Momentaufnahme zum aktuellen Modellzeitpunkt, einschliesslich Wegposition.
    // Main.gd ordnet sie anhand der stabilen ID der passenden Figur zu. Keine Rollenentscheidung in Godot.
    public GArray PersonalZustaendeLesen()
    {
        var ergebnis = new GArray();
        if (modell?.Personalpool is not { } pool) return ergebnis;
        foreach (var p in pool.ZustaendeLesen(uhr.Minute))
            ergebnis.Add(new GDictionary
            {
                ["id"] = p.Id, ["rolle"] = p.Rolle, ["zustand"] = p.Zustand.ToString(),
                ["standortId"] = p.StandortId, ["zielId"] = p.ZielId ?? "",
                ["patientId"] = p.PatientId ?? 0, ["aufgabe"] = p.Aufgabe ?? "",
                ["position"] = new Vector2((float)p.X, (float)p.Z),
                ["abfahrt"] = p.AbfahrtMinute, ["ankunft"] = p.AnkunftMinute
            });
        return ergebnis;
    }

    // Der Aufrufer prueft vorher die Godot-Arbeitsplaetze. Diese Methode prueft die Kernwerte
    // erneut und baut einen neuen Vorlauf auf. Sie schreibt keine JSON-Datei.
    // Kompatibilitaetszugang fuer bisherige reine Zahlenaufrufe. Im dynamischen Betrieb
    // genuegen Zahlen nicht: Personen und ihre individuellen Faehigkeiten muessen mitgegeben werden.
    public string PersonalzahlenAnwenden(GDictionary eingabe)
    {
        if (modell is null) return "Die Offline-Simulation ist nicht geladen.";
        var zahlen = new Dictionary<string, int>();
        string[] rollen = ["Rezeption", "Schwester", "Arzt"];
        if (eingabe.Count != rollen.Length) return "Bitte genau die drei Personalrollen angeben.";
        foreach (string rolle in rollen)
        {
            if (!eingabe.TryGetValue(rolle, out var wert) || wert.VariantType != Variant.Type.Int
                || wert.AsInt64() < 1 || wert.AsInt64() > int.MaxValue)
                return "Bitte fuer " + rolle + " eine ganze Anzahl von mindestens 1 angeben.";
            zahlen[rolle] = (int)wert.AsInt64();
        }
        var bisher = OriginalSimulation.PersonalzahlenLesen();
        if (personalEinsatzplan is not null)
            return "Bitte die vollstaendige Personenliste mit den Arbeitsplaetzen uebernehmen.";
        try
        {
            OriginalSimulation.PersonalzahlenSetzen(zahlen);
            DarstellungsplanVorbereiten();
            foreach (var (rolle, anzahl) in zahlen) personalzahlen[rolle] = anzahl;
            return "";
        }
        catch (Exception ex)
        {
            OriginalSimulation.PersonalzahlenSetzen(bisher);
            return "Personal konnte nicht uebernommen werden: " + ex.Message;
        }
    }

    public void Starten()
    {
        if (modell is null) return;
        if (abgeschlossen) NeuesModell();
        uhr.Starten();
        status = "Offline: SimSharp läuft";
        ZustandMelden();
    }

    public void Pausieren()
    {
        uhr.Pausieren();
        status = "Offline: pausiert";
        ZustandMelden();
    }

    public void Zuruecksetzen()
    {
        if (modell is null) return;
        NeuesModell();
        ZustandMelden();
    }

    public string NeuenLaufStarten(double stunden, bool schnell)
    {
        if (modell is null) return "Die Offline-Simulation ist nicht geladen.";
        if (!double.IsFinite(stunden) || stunden <= 0.0 || stunden > 24.0)
            return "Die Öffnungsdauer muss größer als 0 und höchstens 24 Stunden sein.";

        double vorher = OriginalSimulation.Oeffnungsdauer;
        double minuten = stunden * 60.0;
        bool geaendert = minuten != vorher;
        try
        {
            if (geaendert) OriginalSimulation.OeffnungsdauerSetzen(minuten);
            if (schnell)
            {
                string fehler = NurSimulationAusfuehren();
                if (geaendert && fehler.Length > 0) OriginalSimulation.OeffnungsdauerSetzen(vorher);
                return fehler;
            }

            if (geaendert) DarstellungsplanVorbereiten();
            Starten();
            return "";
        }
        catch (Exception ex)
        {
            if (geaendert) OriginalSimulation.OeffnungsdauerSetzen(vorher);
            return "Simulationslauf konnte nicht vorbereitet werden: " + ex.Message;
        }
    }

    public string NurSimulationAusfuehren()
    {
        if (modell is null) return "Die Offline-Simulation ist nicht geladen.";

        var berichtsdaten = new GArray();
        var auswertung = new StationsAuswertung.Lauf();
        OriginalLauf schnelllauf;
        try
        {
            schnelllauf = LaufVorbereiten(ev =>
            {
                auswertung.Erfassen(new(ev.Zeit, ev.EventTyp, ev.PatientId));
                berichtsdaten.Add(new GDictionary
                {
                    ["zeit"] = ev.Zeit,
                    ["eventTyp"] = ev.EventTyp,
                    ["patientId"] = ev.PatientId
                });
            });
            schnelllauf.Umgebung.Run(schnelllauf.MaximaleDauer);
        }
        catch (Exception ex)
        {
            return "Simulationslauf fehlgeschlagen: " + ex.Message;
        }

        ModellUebernehmen(schnelllauf);
        schnelllaufEreignisse = berichtsdaten;
        stationslauf = auswertung;
        uhr.Abschliessen(dauer);
        abgeschlossen = true;
        status = "Offline: Simulation ohne Animation abgeschlossen";
        ZustandMelden();
        return "";
    }

    public void GeschwindigkeitSetzen(double faktor)
    {
        uhr.GeschwindigkeitSetzen(faktor);
        ZustandMelden();
    }

    public void Fortschalten(double delta)
    {
        if (!uhr.Laeuft || modell is null) return;
        try
        {
            // Ein Frame kann mehrere Schritte enthalten. Bei einer Verletzung bleibt
            // die Anzeige am auslösenden Schritt statt am Ende des Frames stehen.
            double ziel = uhr.Fortschalten(delta, dauer);
            try { modell.BisMinute(ziel); }
            catch
            {
                uhr.PausierenBei((modell.Umgebung.Now - modell.Umgebung.StartDate).TotalMinutes);
                throw;
            }
            if (uhr.Minute >= dauer)
            {
                if (ereignisse.Count != plan.Length)
                    throw new InvalidOperationException("SimSharp-Ereignisse fehlen am Tagesende.");
                abgeschlossen = true;
                uhr.Pausieren();
                status = "Offline: Simulation abgeschlossen";
            }
            ZustandMelden();
        }
        catch (Exception ex)
        {
            uhr.Pausieren();
            status = "Offline-Fehler: " + ex.Message;
            GD.PushError(ex.ToString());
            ZustandMelden();
        }
    }

    public GDictionary ZustandLesen() => new()
    {
        ["zeit"] = uhr.Minute, ["geschwindigkeit"] = uhr.Geschwindigkeit, ["laeuft"] = uhr.Laeuft,
        ["abgeschlossen"] = abgeschlossen, ["ereigniszahl"] = schnelllaufEreignisse?.Count ?? ereignisse.Count,
        ["belegung"] = StationsberichtBridge.BelegungDarstellen(stationslauf),
        ["nurSimulation"] = schnelllaufEreignisse is not null,
        ["lauf"] = lauf, ["dauer"] = dauer, ["oeffnungsdauer"] = oeffnungsdauer,
        ["verbunden"] = modell is not null, ["status"] = status,
        ["minutenProSekunde"] = MinutenProSekunde
    };

    public GArray DarstellungsplanLesen() => ereignisse;
    public GArray AuswertungsereignisseLesen() => schnelllaufEreignisse ?? ereignisse;
    public GDictionary StationsberichtLesen() =>
        StationsberichtBridge.Darstellen(stationslauf.Abschliessen(dauer, oeffnungsdauer));
    private void ZustandMelden() => EmitSignal(SignalName.ZustandGeaendert, ZustandLesen());
}

/// <summary>
/// Einzige Zeitquelle des Offline-Modus. Sie enthält keine fachliche Simulation,
/// sondern übersetzt ausschließlich Godot-Framezeit in monotone Simulationsminuten.
/// </summary>
internal sealed class OfflineSimulationsuhr(double minutenProSekunde)
{
    public double Minute { get; private set; }
    public double Geschwindigkeit { get; private set; } = 1;
    public bool Laeuft { get; private set; }

    public void Starten() => Laeuft = true;
    public void Pausieren() => Laeuft = false;

    public void PausierenBei(double minute)
    {
        Minute = minute;
        Pausieren();
    }

    public void Abschliessen(double endeMinute)
    {
        PausierenBei(endeMinute);
    }

    public void Zuruecksetzen()
    {
        Minute = 0;
        Laeuft = false;
    }

    public void GeschwindigkeitSetzen(double faktor)
    {
        if (!double.IsFinite(faktor) || faktor is < 0.5 or > 5)
            throw new ArgumentOutOfRangeException(nameof(faktor));
        Geschwindigkeit = faktor;
    }

    public double Fortschalten(double realeSekunden, double endeMinute)
    {
        if (!double.IsFinite(realeSekunden) || realeSekunden < 0)
            throw new ArgumentOutOfRangeException(nameof(realeSekunden));
        if (!Laeuft) return Minute;
        Minute = Math.Min(endeMinute, Minute + realeSekunden * minutenProSekunde * Geschwindigkeit);
        return Minute;
    }
}
