# Festival Jam (werktitel)

Mobiel puzzelspel in Godot 4.7.2, verticaal. Bezoekers wachten in de rij voor een festival.
Kies welke kaart op een van de drie poortjes komt: die kleur mag naar binnen, zoveel mensen als er
stippen op staan. Daarna is het poortje weer vrij. Zijn alle poortjes bezet en mag de voorste
nergens door, dan is het verloren. Wie binnen is danst voor het podium.

Proef: `?spel=proef` opent kleine puzzels om te vergelijken (map `proto/`): level 1 kaartjesstapel,
level 2 schuif naar je poort, level 3 kaartpiramide. Maken en controleren: `godot --headless --path . -s tools/make_trial.gd`.

Laadscherm: pas `web/shell.src.html` aan en draai `python3 web/make_shell.py <Sora.woff2>` (lettertype van het
aosolutions-logo, uit npm-pakket @fontsource-variable/sora); dat schrijft `web/shell.html`. Beeld: stap `poster` in
`art/build_art.py`; het rennende poppetje is stap `runner`, daarna omgezet naar `web/runner.webp`.

## Indeling

| Map | Wat |
| --- | --- |
| `core/` | Spelregels, leveldata en oplosser, zonder beeld |
| `game/` | Alles wat je ziet: figuren, poortjes, kaarten, podium, camera, interface |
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
`-- people`, `stage`, `decor`, `ground`, `light`, `shadows` of `poster`. Daarna het project opnieuw importeren.

Het spelpakket mag hooguit 8 MB zijn; de build faalt als het groter wordt.

Een push naar `main` controleert de levels, speelt ze automatisch en zet de webversie op
GitHub Pages. Eén keer instellen: Settings → Pages → Source: **GitHub Actions**.
Testen op een bepaald level kan met `?level=7` achter het adres.

Lettertype: Baloo 2, SIL Open Font License (`game/baloo2-OFL.txt`).
