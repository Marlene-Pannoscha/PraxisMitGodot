using System.Text.Json;
using simSharpSimulation;
using SimSharp;

static void Pruefe(bool bedingung, string text)
{
    if (!bedingung) throw new InvalidOperationException(text);
    Console.WriteLine("OK: " + text);
}

var konfiguration = PersonalKonfiguration.Laden();
var ressourcenpfad = Path.Combine(AppContext.BaseDirectory, "Ressourcen", "personal.json");
Pruefe(File.Exists(ressourcenpfad), "Die zentrale Personal-JSON wird mit dem Kern ins Ausgabeverzeichnis kopiert");
Pruefe(File.ReadAllText(ressourcenpfad) == konfiguration.Json, "Der Standardlader verwendet die ausgelieferte Simulationsressource");
using var json = JsonDocument.Parse(konfiguration.Json);
Pruefe(json.RootElement.GetProperty("personal").GetArrayLength() == konfiguration.Personen.Count,
    "JSON fuer Godot und validierte Kerndefinitionen enthalten dieselben Personen");
var flexibel = konfiguration.Personen.Single(p => p.Id == "S1");
var matrix = new Dictionary<string, (string Stammrolle, string[] Rollen)>
{
    ["S1"] = ("Schwester", new[] { "Schwester", "Rezeption" }),
    ["S2"] = ("Schwester", new[] { "Schwester" }),
    ["S3"] = ("Schwester", new[] { "Schwester", "Rezeption" }),
    ["R1"] = ("Rezeption", new[] { "Rezeption", "Schwester" }),
    ["A1"] = ("Arzt", new[] { "Arzt", "Schwester" }),
    ["A2"] = ("Arzt", new[] { "Arzt" })
};
Pruefe(konfiguration.Personen.Count == matrix.Count, "Genau sechs Personalvorlagen der gewünschten Matrix");
foreach (var person in konfiguration.Personen)
{
    var erwartet = matrix[person.Id];
    Pruefe(person.Stammrolle == erwartet.Stammrolle && person.Qualifikationen.SequenceEqual(erwartet.Rollen),
        "Stammrolle und Fähigkeiten der Vorlage " + person.Id);
}
Pruefe(flexibel.Stammrolle == "Schwester" && flexibel.Qualifikationen.SequenceEqual(new[] { "Schwester", "Rezeption" }),
    "Die verschobene Konfiguration erhaelt individuelle Qualifikationen");
Pruefe(PersonalKonfiguration.AusJson("{\"personal\":[{\"id\":\"alt\",\"qualifikationen\":[\"Rezeption\"]}]}").Personen.Single().Stammrolle == "Rezeption",
    "Alte Personaleintraege ohne explizite Stammrolle bleiben kompatibel");
Pruefe(json.RootElement.GetProperty("personal").EnumerateArray().Single(p => p.GetProperty("id").GetString() == flexibel.Id)
    .GetProperty("einsatzrolle").GetString() == "Schwester", "Startrollen und Darstellungsmetadaten bleiben im JSON fuer Godot erhalten");

var ausText = PersonalKonfiguration.AusJson(konfiguration.Json);
Pruefe(ausText.Json == konfiguration.Json && ausText.Personen.Select(p => p.Id).SequenceEqual(konfiguration.Personen.Select(p => p.Id)),
    "JSON-Parser und Dateilader liefern dieselbe Konfiguration");
foreach (string ungueltigesJson in new[]
{
    "{}", "{\"personal\":[]}", "{\"personal\":[{}]}",
    "{\"schema_version\":2,\"personal\":[]}",
    "{\"schema_version\":\"1\",\"personal\":[]}",
    "{\"personal\":[{\"id\":\"A\",\"qualifikationen\":[42]}]}",
    "{\"personal\":[{\"id\":\"A\",\"qualifikationen\":[\"Arzt\",\"Arzt\"]}]}",
    "{\"personal\":[{\"id\":\"A\",\"qualifikationen\":[\"Arzt\"],\"stammrolle\":\"Schwester\"}]}",
    "{\"personal\":[{\"id\":\"A\",\"qualifikationen\":[\"Arzt\"]},{\"id\":\"A\",\"qualifikationen\":[\"Arzt\"]}]}"
})
{
    bool abgewiesen = false;
    try { PersonalKonfiguration.AusJson(ungueltigesJson); }
    catch (ArgumentException) { abgewiesen = true; }
    Pruefe(abgewiesen, "Ausgelagerte JSON-Validierung weist ungueltige Konfiguration ab");
}
string[] eingabeRollen = { "Schwester" };
var personAusModell = new PersonalDefinition("S", "Schwester", eingabeRollen);
eingabeRollen[0] = "Arzt";
Pruefe(personAusModell.Qualifikationen.Single() == "Schwester", "Das Personenmodell bleibt unabhaengig vom JSON-Lader unveraenderlich");

var env = new Simulation();
var pool = new PersonalRollenPool(env, new[] { flexibel });
Pruefe(pool.Anzahl == 1 && pool.FreiePersonalIds("Schwester").Count == 1 && pool.FreiePersonalIds("Rezeption").Count == 1,
    "Die verschobene Rollenpool-Klasse fuehrt eine Person in allen erlaubten Idle Queues");
bool fertig = false;
IEnumerable<Event> Rezeption()
{
    using var auftrag = pool.Anfordern("Rezeption");
    yield return auftrag.Ereignis;
    Pruefe(pool.FreiePersonalIds("Schwester").Count == 0, "Reserviertes Personal fehlt auch in der anderen Idle Queue");
    yield return env.Timeout(TimeSpan.FromMinutes(3));
}
IEnumerable<Event> Schwester()
{
    using var auftrag = pool.Anfordern("Schwester");
    yield return auftrag.Ereignis;
    Pruefe((env.Now - env.StartDate).TotalMinutes == 3 && auftrag.Person?.Id == flexibel.Id,
        "Echte SimSharp-Prozesse wechseln nach Freigabe zur wartenden Rolle");
    fertig = true;
}
env.Process(Rezeption());
env.Process(Schwester());
env.Run(TimeSpan.FromMinutes(4));
Pruefe(fertig && pool.AnzahlWartend == 0 && pool.FreiePersonalIds("Schwester").Count == 1,
    "Beide Prozesse enden und geben die Person korrekt frei");

using (var besetzt = pool.Anfordern("Rezeption"))
{
    using var abbruch = pool.Anfordern("Schwester", -10);
    abbruch.Dispose();
    abbruch.Dispose();
    using var spaeter = pool.Anfordern("Rezeption", 2);
    using var zuerst = pool.Anfordern("Schwester", 1);
    using var gleich = pool.Anfordern("Rezeption", 1);
    besetzt.Dispose();
    Pruefe(zuerst.Person is not null && gleich.Person is null && spaeter.Person is null && abbruch.Person is null,
        "Abbruch und Rollenrang bleiben nach der Umordnung korrekt");
    zuerst.Dispose();
    Pruefe(spaeter.Person is not null && gleich.Person is null, "Innerhalb einer Rolle gilt FIFO trotz verschiedener Prioritaetswerte");
}

// Testdateien bleiben in einem eigenen temporaeren Verzeichnis.
var testordner = Path.Combine(Path.GetTempPath(), "personal-konfiguration-" + Guid.NewGuid().ToString("N"));
Directory.CreateDirectory(testordner);
try
{
    var testpfad = Path.Combine(testordner, "personal.json");
    File.WriteAllText(testpfad, "{\"personal\":[{\"id\":\"A\",\"qualifikationen\":[\"Arzt\"]}]}");
    Pruefe(PersonalKonfiguration.Laden(testpfad).Personen.Single().Id == "A",
        "Ein expliziter Konfigurationspfad funktioniert ohne Godot");
    File.WriteAllText(testpfad, "{\"personal\":[{\"id\":\"A\",\"qualifikationen\":[\"Unbekannt\"]}]}");
    bool abgewiesen = false;
    try { PersonalKonfiguration.Laden(testpfad); }
    catch (ArgumentException) { abgewiesen = true; }
    Pruefe(abgewiesen, "Der zentrale Lader weist ungueltige Qualifikationen ab");
}
finally
{
    File.Delete(Path.Combine(testordner, "personal.json"));
    Directory.Delete(testordner);
}
Console.WriteLine("PERSONALKONFIGURATION UND ROLLENPOOL: BESTANDEN");
DynamischesPersonalTests.Pruefe();
PersonalPrioritaetTests.Pruefe();
