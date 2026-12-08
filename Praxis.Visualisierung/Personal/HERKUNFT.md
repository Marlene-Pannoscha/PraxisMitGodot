# Gobkit-Personalfiguren

`WardOrderly.glb`, `WardNurse.glb` und `WhiteCoatDoctor.glb` stammen aus dem
kostenlosen [Gobkit Character Pack Vol. 5](https://gobkit.itch.io/gobkit-free-character-pack-vol-5).
Die Dateien wurden am 10.11.2026 aus dem offiziellen
[Gobkit-Manifest](https://gobkit.com/api/free) geladen. Das Paket ist unter
CC0 1.0 veroeffentlicht.

Die Rezeption verwendet `Receptionist.glb` aus dem
[Gobkit Character Pack Vol. 2](https://gobkit.com/api/free), direkt geladen von
https://gobkit.com/freebies/human002/Receptionist.glb am 10.11.2026.
Auch dieses Modell ist unter CC0 1.0 veroeffentlicht und enthaelt `Idle`.
`WardOrderly.glb` wird nicht mehr fuer die Rezeption verwendet.

Die Modelle und Texturen liegen nach der Umstrukturierung in [Modelle/](./Modelle/).
[`Personal.gd`](./Personal.gd) verwendet die `Idle`-Animation. Die
Arbeitsplaetze stehen in [Praxislayout](../Konfiguration/Praxislayout/README.md). Im Offline-Modus
werden auch Personen und Zuordnungen unter `offline_personal` dort gespeichert.
Personalanzahlen ergeben sich aus den Einsatzrollen der gespeicherten Personen.
Die separate `besetzung.json` wurde entfernt und kann fuer den spaeteren Server-Modus
wieder angelegt werden.
Der Simulationskern liefert keine raeumlichen Personalwege.
