using Godot;
using simSharpSimulation;

/// <summary>Godot liest die Personalvorlagen ueber den zentralen Simulationslader.</summary>
public partial class PersonalKonfigurationBridge : RefCounted
{
    // ROLLENWECHSEL - Godot erhaelt die zentrale Personal-JSON aus dem Kern.
    // Diese Bruecke liest nur Vorlagen; sie stellt keine Person ein und schreibt keine Datei.
    public string Lesen()
    {
        try
        {
            return PersonalKonfiguration.Laden().Json;
        }
        catch (Exception ex)
        {
            GD.PushError("Personalkonfiguration konnte nicht geladen werden: " + ex.Message);
            return "";
        }
    }
}
