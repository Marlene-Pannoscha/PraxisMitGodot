using System.Runtime.CompilerServices;
using simSharpSimulation;

internal static class PersonalrollenAssertions
{
    public static void Assert(bool bedingung, string text,
        [CallerArgumentExpression(nameof(bedingung))] string? ausdruck = null,
        [CallerLineNumber] int zeile = 0)
    {
        if (!bedingung)
            throw new InvalidOperationException($"Assertion fehlgeschlagen in Zeile {zeile}: {text} ({ausdruck})");
    }

    public static string? RolleFuerBehandlungsbeginn(string eventTyp) => eventTyp switch
    {
        "startet_rezeption" => "Rezeption",
        "startet_schwester_prozess" => "Schwester",
        "startet_arzt_behandlung" => "Arzt",
        _ => null
    };

    public static string? RolleFuerBehandlungsende(string eventTyp) => eventTyp switch
    {
        "beendet_rezeption" => "Rezeption",
        "beendet_schwester_prozess" => "Schwester",
        "beendet_arzt_behandlung" => "Arzt",
        _ => null
    };

    public static string? RolleFuerBehandlungsereignis(string eventTyp) =>
        RolleFuerBehandlungsbeginn(eventTyp) ?? RolleFuerBehandlungsende(eventTyp);

    public static bool WarteschlangeEntfernen(Dictionary<int, HashSet<string>> warteschlangen,
        int patientId, string rolle)
    {
        if (!warteschlangen.TryGetValue(patientId, out var patientenWarteschlangen))
            return false;

        bool entfernt = patientenWarteschlangen.Remove(rolle);
        if (patientenWarteschlangen.Count == 0)
            warteschlangen.Remove(patientId);
        return entfernt;
    }
}
