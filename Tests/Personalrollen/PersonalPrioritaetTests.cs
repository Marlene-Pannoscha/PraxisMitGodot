using simSharpSimulation;
using SimSharp;

internal static class PersonalPrioritaetTests
{
    private static void Sicher(bool wert, string text)
    {
        if (!wert) throw new InvalidOperationException(text);
        Console.WriteLine("OK: " + text);
    }

    public static void Pruefe()
    {
        var arzt = new PersonalDefinition("flex_arzt", "Arzt", new[] { "Arzt", "Schwester", "Rezeption" });
        var schwester = new PersonalDefinition("flex_schwester", "Schwester", new[] { "Schwester", "Rezeption" });
        var rezeption = new PersonalDefinition("empfang", "Rezeption", new[] { "Rezeption" });
        var pool = new PersonalRollenPool(new Simulation(), new[] { arzt });
        using var besetzt = pool.Anfordern("Rezeption");
        using var r = pool.Anfordern("Rezeption", -100);
        using var s = pool.Anfordern("Schwester", -50);
        using var aSpaeter = pool.Anfordern("Arzt", 5);
        using var aZuerst = pool.Anfordern("Arzt", 1);
        using var aGleich = pool.Anfordern("Arzt", 1);
        Sicher(besetzt.Person?.Id == arzt.Id && aZuerst.Person is null,
            "Neue Arztaufgabe unterbricht weder laufende Aufgabe noch Reservierung");
        besetzt.Dispose();
        Sicher(aZuerst.Person?.Id == arzt.Id && aGleich.Person is null && aSpaeter.Person is null && s.Person is null && r.Person is null,
            "Wartende Arztaufgabe hat trotz niedrigerer Patientenpriorität Vorrang vor Schwester und Rezeption");
        Sicher(new[] { "Arzt", "Schwester", "Rezeption" }.All(rolle => pool.FreiePersonalIds(rolle).Count == 0),
            "Reservierter Arzt fehlt gleichzeitig in allen drei Idle-Warteschlangen");
        aZuerst.Dispose();
        Sicher(aGleich.Person is not null && aSpaeter.Person is null, "Innerhalb gleicher Rolle und Priorität gilt FIFO");
        aGleich.Dispose();
        Sicher(aSpaeter.Person is not null && s.Person is null, "Alle ausführbaren Arztaufgaben kommen vor Schwesteraufgaben");
        aSpaeter.Dispose();
        Sicher(s.Person is not null && r.Person is null, "Nach Arzt folgt Schwester vor Rezeption");
        s.Dispose();
        Sicher(r.Person is not null, "Wartende Rezeption wird bei Freigabe ohne neuen Patienten zugewiesen");
        r.Dispose();
        Sicher(pool.AnzahlWartend == 0 && pool.FreiePersonalIds("Arzt").Count == 1,
            "Wiederholte Freigaben erzeugen keine doppelten Idle-Einträge");

        // Absichtlich umgekehrte Reihenfolge: Spezialistenwahl darf nicht vom JSON abhängen.
        var team = new PersonalRollenPool(new Simulation(), new[] { arzt, schwester, rezeption });
        using var empfang = team.Anfordern("Rezeption");
        using var pflege = team.Anfordern("Schwester");
        using var medizin = team.Anfordern("Arzt");
        Sicher(empfang.Person?.Id == rezeption.Id && pflege.Person?.Id == schwester.Id && medizin.Person?.Id == arzt.Id,
            "Zuerst weniger vielseitiges Personal: Rezeptionistin, Schwester, dann Arzt");
        Sicher(new[] { empfang.Person!.Id, pflege.Person!.Id, medizin.Person!.Id }.Distinct().Count() == 3,
            "Drei gleichzeitige Aufgaben reservieren drei unterschiedliche Personen");

        var fifo = new PersonalRollenPool(new Simulation(), new[] {
            new PersonalDefinition("eins", "Rezeption", new[] { "Rezeption" }),
            new PersonalDefinition("zwei", "Rezeption", new[] { "Rezeption" }) });
        using var erste = fifo.Anfordern("Rezeption");
        erste.Dispose();
        using var zweite = fifo.Anfordern("Rezeption");
        Sicher(zweite.Person?.Id == "zwei", "Bei gleich vielen Fähigkeiten bleibt die FIFO-Personenreihenfolge erhalten");

        // Nicht ausführbare Arztaufgaben blockieren keine anderen freien Arbeitsplätze.
        var env = new Simulation();
        var plan = new PersonalEinsatzplan(new[] { arzt, schwester }, new[] {
            new PersonalArbeitsplatz("A", "Arzt", "A", 0, 0),
            new PersonalArbeitsplatz("S", "Schwester", "S", 0, 0) },
            new Dictionary<string, string> { [arzt.Id] = "A", [schwester.Id] = "S" });
        var eng = new PersonalRollenPool(env, plan, 42);
        using var arztAktiv = eng.Anfordern("Arzt");
        using var arztWartend = eng.Anfordern("Arzt");
        using var pflegeAktiv = eng.Anfordern("Schwester");
        Sicher(arztWartend.Person is null && pflegeAktiv.Person?.Id == schwester.Id,
            "Nicht ausführbarer Arztauftrag lässt passende Schwesteraufgabe zu");
        Console.WriteLine("ROLLENPRIORITÄT UND PERSONENAUSWAHL: BESTANDEN");
    }
}
