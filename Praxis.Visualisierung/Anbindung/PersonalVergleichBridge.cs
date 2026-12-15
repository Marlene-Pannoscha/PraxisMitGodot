using Godot;
using Praxis.Visualisierung.Anbindung;
using System.Text.Json;

/// <summary>
/// Schnittstelle zwischen der Godot-Oberfläche (GDScript) und der C#-Vergleichsrechnung.
/// Die eigentliche Szenarienbildung und Simulation liegen in PersonalSzenarienVergleich.
/// Diese Klasse nimmt JSON als Text entgegen und gibt das Ergebnis ebenfalls als JSON zurück.
/// So muss GDScript keine C#-Simulationsobjekte oder verschachtelten .NET-Sammlungen kennen.
/// </summary>
/// <remarks>
/// RefCounted ist ein Godot-Objekt mit Referenzzählung; die Bridge benötigt keinen eigenen
/// Node im Szenenbaum. partial wird für die von Godot erzeugte C#-Anbindung benötigt.
/// Beide Methoden arbeiten synchron. Berechnen startet selbst keinen Hintergrundprozess:
/// In der Oberfläche ruft der separate VergleichWorker diese Methode auf, damit die
/// statische Simulationskonfiguration des laufenden Hauptfensters unverändert bleibt.
/// </remarks>
public partial class PersonalVergleichBridge : RefCounted
{
    /// <summary>
    /// Liefert die möglichen Vergleiche für die übergebene Ausgangsbesetzung und den
    /// vorbereiteten Grundriss. Hier wird noch kein Simulationslauf ausgeführt.
    /// </summary>
    /// <param name="plan">JSON mit Personen, Startzuordnungen und vorhandenen Arbeitsplätzen.</param>
    /// <returns>JSON mit szenarien und ausgeschlossen; bei einem Fehler mit dem Feld fehler.</returns>
    public string Optionen(string plan)
    {
        try { return PersonalSzenarienVergleich.Optionen(plan); }
        // Auch Fehler bleiben im vereinbarten JSON-Format. GDScript kann das Feld
        // "fehler" prüfen und eine Meldung anzeigen, statt eine .NET-Ausnahme behandeln zu müssen.
        catch (Exception ex) { return JsonSerializer.Serialize(new { fehler = ex.Message }); }
    }

    /// <summary>
    /// Berechnet jedes zulässige Personalszenario einmal ohne und einmal mit Rollenwechsel.
    /// Liefert Kennzahlen und Personenzeiten zur Anzeige und zum Diagrammexport zurück.
    /// </summary>
    /// <param name="plan">JSON des vorbereiteten Plans einschließlich Wegen und optionaler Öffnungsdauer.</param>
    /// <returns>Ergebnis-JSON oder ein JSON-Objekt mit fehler, wenn die Berechnung scheitert.</returns>
    public string Berechnen(string plan)
    {
        try { return PersonalSzenarienVergleich.Berechnen(plan); }
        catch (Exception ex) { return JsonSerializer.Serialize(new { fehler = ex.Message }); }
    }
}
