using simSharpSimulation;

internal static class PersonalrollenTestdaten
{
    public static PersonalEinsatzplan Standardplan()
    {
        var person = new PersonalDefinition("team_alpha", "Rezeption", new[] { "Rezeption", "Schwester" });
        var plaetze = new[]
        {
            new PersonalArbeitsplatz("R", "Rezeption", "Empfang", 0, 0),
            new PersonalArbeitsplatz("S", "Schwester", "Vorbereitung", 60, 0)
        };
        return new PersonalEinsatzplan(new[] { person }, plaetze,
            new Dictionary<string, string> { [person.Id] = "R" }, meterProSekunde: 1);
    }
}
