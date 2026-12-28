# Festival Jam

Mobiel puzzelspel in Godot 4.7.2, verticaal. Groepen bezoekers staan op een veld met gekleurde poorten
aan alle kanten. Schuif een groep recht voor de poort van zijn kleur: is de weg ernaartoe vrij, dan lopen ze
zelf naar buiten en over de rondweg naar het festival. Is iedereen weg voor de tijd om is, dan schuift het
beeld naar het podium en is het feest. Vanaf level 11 staan er plantenbakken in de weg, vanaf level 16 zijn er
groepen op slot tot er genoeg andere groepen weg zijn. Vanaf 21: pijlen (schuift maar één kant op), 31: twee groepen
op elkaar, 41: poorten die later opengaan; 101: kisten die verdwijnen, 151: smalle poorten; tot en met level 250. Daarna zegt het spel dat er
meer levels komen en krijg je verrassingslevels. Zet je er bestanden bij in `levels/`, dan gaan spelers daar vanzelf verder.
Elke twintig levels een andere plek (`PLACES` in `game/board.gd`).

Laadscherm: pas `web/shell.src.html` aan en draai `python3 web/make_shell.py <Sora.woff2>` (lettertype van het
aosolutions-logo, uit npm-pakket @fontsource-variable/sora); dat schrijft `web/shell.html`. Beeld: stap `poster` in
`art/build_art.py`; het rennende poppetje is stap `runner`, daarna omgezet naar `web/runner.webp`.

Het spel begint op het beginscherm (`game/home.gd`) met tabbladen voor winkel, ranglijst, collectie en je festival (`game/pages.gd`).
Levens, prijzen en vanaf welk level iets opengaat staan in `game/wallet.gd`, de kaarten in `game/cards.gd`.
Attracties om te kopen, met prijs en plek, staan in `game/festival.gd`; de modellen komen uit `art/build_art.py -- fest fest_icons`.

Knoppen, vensters, iconen en gezichten in de menu's zijn plaatjes uit Blender (`art/build_art.py -- ui ui_big ui_faces ui_shapes`); `game/ui.gd` tekent ze op maat en in kleur.
Een poort zuigt een groep pas aan als je hem vlakbij loslaat (`_pull` in `game/puzzle.gd`). De
ranglijst is tegen verzonnen rivalen (`game/rivals.gd`); dat staat er in het spel ook bij. In de webversie zijn aankopen en filmpjes nep
en herkenbaar als TEST; in de Android-app lopen ze via Google (`game/store.gd` en `android_plugin/`). Met `?level=7` sla je het beginscherm over.

Vooraf kies je startvoordelen (vanaf level 8): 15 seconden erbij, twee groepen meteen weg, of dubbele munten.
Tijdens het spel zijn er andere hulpjes: klok 10 seconden stil (vanaf level 3), één groep laten crowdsurfen (5), of een hele kleur (7). De eerste
keer wordt een hulpje uitgelegd en is het gratis. Teksten in vier talen: `game/text.csv`. Is de tijd om, dan
kan je door met 30 extra seconden. Vanaf level 20 heeft elk vijfde level (en na 50 ook die op een 8) een groter en voller veld van 7 bij 9: `large()` in
`tools/make_levels.cpp`. Betalen gaat met munten of een filmpje; alle prijzen staan in
`game/wallet.gd`.

De vorige versie blijft op het hoofdadres staan, de nieuwe staat in `/nieuw/`: zie `VORIGE` in
`.github/workflows/web.yml` en `tools/build_web.sh`.

## Indeling

| Map | Wat |
| --- | --- |
| `core/` | Spelregels, levels lezen en oplosser, zonder beeld |
| `game/` | Alles wat je ziet: veld, poorten, figuren, podium, camera, interface |
| `game/art/` | Modellen en plaatjes, gemaakt door Blender |
| `art/` | Het Blender-script dat ze maakt |
| `levels/` | Eén JSON-bestand per level |
| `tools/` | Levels maken en controleren, automatische speltest |
| `engine/` | Kleine webversie van Godot (`web.zip`) en hoe die gebouwd is |
| `web/` | Laadscherm van de webversie en de privacyverklaring |
| `android/`, `android_plugin/`, `addons/winkel/` | Iconen, koppeling met Google (Java) en het stuk dat die in de app zet |
| `store/` | Alles voor Google Play: beelden, teksten en `STAPPEN.md` |

## Opdrachten

```sh
godot --path .                                                              # spelen
godot --headless --path . -s tools/check_levels.gd                          # oplosbaarheid
godot --headless --fixed-fps 60 --path . -s tools/playtest.gd               # speltest
godot --headless --fixed-fps 60 --path . -s tools/stresstest.gd             # raar doen, mag nooit stuk
godot --headless --fixed-fps 60 --path . -s tools/helptest.gd               # hulpjes, munten, vrijspelen
godot --headless --fixed-fps 60 --path . -s tools/shoptest.gd               # echte winkel (nagemaakte Google), opslaan, einde
tools/build_android.sh                                                      # app voor Google Play, uitleg bovenin het bestand
g++ -O2 -std=c++17 -o /tmp/make_levels tools/make_levels.cpp && /tmp/make_levels levels 7 7   # level 7 opnieuw maken
godot --headless --path . -s tools/retime.gd                              # daarna: krappe tijden uitrekenen
```

Alle geluiden en muziek zijn zelf gemaakt: `python3 art/make_sound.py` (numpy en ffmpeg nodig).

Graphics opnieuw maken (Blender 4.5): `blender -b -P art/build_art.py`, of één deel met
`-- people`, `stage`, `decor`, `ground`, `light`, `shadows`, `poster` of `runner`. Daarna het project opnieuw importeren.

Het spelpakket mag hooguit 8 MB zijn; de build faalt als het groter wordt.

Een push naar `main` controleert de levels, speelt ze automatisch en zet de webversie op
GitHub Pages. Eén keer instellen: Settings → Pages → Source: **GitHub Actions**.
Testen op een bepaald level kan met `?level=7` achter het adres.

Lettertype: Baloo 2, SIL Open Font License (`game/baloo2-OFL.txt`).
