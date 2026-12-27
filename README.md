# Festival Jam (werktitel)

Mobiel puzzelspel in Godot 4.7.2, verticaal. Open het festivalvak waar de rij om vraagt;
wie een andere kleur heeft, gaat naar een van de zes wachtplekken. Past er iemand niet meer
bij, dan is het verloren.

## Indeling

| Map | Wat |
| --- | --- |
| `core/` | Spelregels, leveldata en oplosser, zonder beeld |
| `game/` | Alles wat je ziet: figuren, vakken, camera, interface |
| `game/art/` | Modellen en plaatjes, gemaakt door Blender |
| `art/` | Het Blender-script dat ze maakt |
| `levels/` | Eén JSON-bestand per level |
| `tools/` | Levels maken en controleren, automatische speltest |
| `web/` | Laadscherm van de webversie |

## Opdrachten

```sh
godot --path .                                                              # spelen
godot --headless --path . -s tools/check_levels.gd                          # oplosbaarheid
godot --headless --fixed-fps 60 --path . -s tools/playtest.gd               # speltest
godot --headless --path . -s tools/make_levels.gd -- 7                      # level 7 opnieuw maken
```

Graphics opnieuw maken (Blender 4.5): `blender -b -P art/build_art.py`, of één deel met
`-- people`, `stage`, `decor`, `ground`, `light` of `shadows`. Daarna het project opnieuw importeren.

Het spelpakket mag hooguit 8 MB zijn; de build faalt als het groter wordt.

Een push naar `main` controleert de levels, speelt ze automatisch en zet de webversie op
GitHub Pages. Eén keer instellen: Settings → Pages → Source: **GitHub Actions**.
Testen op een bepaald level kan met `?level=7` achter het adres.

Lettertype: Baloo 2, SIL Open Font License (`game/baloo2-OFL.txt`).
