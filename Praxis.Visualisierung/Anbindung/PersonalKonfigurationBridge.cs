using Godot;
using simSharpSimulation;

/// <summary>Godot liest die Personalvorlagen ueber den zentralen Simulationslader.</summary>
public partial class PersonalKonfigurationBridge : RefCounted
{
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
