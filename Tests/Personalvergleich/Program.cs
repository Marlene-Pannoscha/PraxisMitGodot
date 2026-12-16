using Praxis.Visualisierung.Anbindung;

if (args.Length == 1 && args[0] == "--pruefe-wartezeiten")
{
    SzenarienOptionTests.PruefeWartezeiten();
    return;
}
if (args.Length == 2 && args[0] == "--pruefe-optionen")
{
    SzenarienOptionTests.Pruefe(File.ReadAllText(args[1]));
    return;
}
bool rollenvergleich = args.Length == 3 && args[2] == "--rollenvergleich";
if (args.Length != 2 && !rollenvergleich)
    throw new ArgumentException("Plan-JSON und Ergebnis-JSON, optional --rollenvergleich angeben.");
string ausgabe = PersonalSzenarienVergleich.Berechnen(File.ReadAllText(args[0]), rollenvergleich);
File.WriteAllText(args[1], ausgabe);
Console.WriteLine(ausgabe);
