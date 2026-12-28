# Festival Jam in Google Play zetten

Wat klaar is, staat hieronder als "klaar". De rest kan alleen jij doen, want daar zijn jouw accounts en documenten voor nodig.

## 1. Accounts
1. **Google Play Console**: account aanmaken, identiteit en adres laten controleren.
2. **Betalingsprofiel** (Play Console, Instellingen): nodig voor aankopen.
3. **AdMob** (admob.google.com): app toevoegen, Android, "nog niet in een winkel". Maak twee advertentieblokken:
   - *Met beloning* (rewarded)
   - *Interstitial*
4. AdMob, **Privacy en berichten**: zet het Europese toestemmingsbericht aan (AVG). Zonder dit bericht krijg je in Europa geen of weinig reclame. Vul daar ook de link naar de privacyverklaring in.

## 2. Jouw nummers in het spel
In `project.godot` onder `[winkel]`. Deze nummers zijn niet geheim.

| Regel | Waar te vinden |
|---|---|
| `admob_app` | AdMob, App-instellingen (met een `~`) |
| `admob_film` | het blok met beloning (met een `/`) |
| `admob_between` | het interstitial-blok (met een `/`) |
| `play_key` | Play Console, Te gelde maken, Instellingen, licentiesleutel |

Klik nooit zelf op je eigen echte reclame: daar kan AdMob je account voor sluiten. Voeg je telefoon in AdMob toe als testapparaat.

## 3. Uploadsleutel
Het bestand `festivaljam-upload.jks` met het wachtwoord heb je apart gekregen. Bewaar beide op twee veilige plekken. **Nooit in de repository.**
Bouwen via GitHub kan ook (Actions, "Android-app bouwen"). Zet dan eerst onder Settings, Secrets, Actions:
`UPLOAD_KEY` (de uitkomst van `base64 -w0 festivaljam-upload.jks`) en `UPLOAD_PASSWORD`.

## 4. App aanmaken in Play Console
- Naam *Festival Jam*, taal Engels, **game**, **gratis**.
- Laat Google de app ondertekenen (Play App Signing, staat standaard aan).
- Pakketnaam `com.aosolutions.festivaljam`: na de eerste upload voor altijd vast.
- Teksten: `teksten.md`. Icoon: `icoon_512.png`. Banner: `banner_1024x500.png`. Schermfoto's: `schermfotos/`.
- Categorie: Puzzel. Privacyverklaring: https://aosolutions58.github.io/festival-jam/privacy.html

## 5. Formulieren (App-content)
| Vraag | Antwoord |
|---|---|
| Bevat reclame | Ja |
| Toegang tot de app | Alles is zonder inloggen te gebruiken |
| Doelgroep | 13-15, 16-17, 18+. Niet jonger, anders gelden de regels voor kinderapps |
| Spreekt het kinderen aan? | Antwoord eerlijk: de vrolijke figuren kunnen kinderen aanspreken, ook al is het spel voor 13+. "Ja" mag; Google kan er dan een label "niet voor kinderen ontworpen" bij zetten |
| Reclame-ID | Ja, voor reclame, metingen en fraudepreventie |
| Nieuws, gezondheid, overheid, financieel | Nee |
| Handelaar (EU) | Ja |

**Let op bij 13-15 jaar:** in Nederland en Duitsland mogen kinderen onder de 16 niet zelf toestemming geven voor reclame op maat. Zet de leeftijd daarom op 16+ of laat dit nakijken; in AdMob kun je ook overal reclame *niet op maat* kiezen (brengt minder op).

**Leeftijdsclassificatie (IARC)**: spel; geen geweld, seks, gokken, drugs of grof taalgebruik; geen contact tussen spelers; geen locatie delen; **wel** digitale aankopen. Er zitten geen willekeurige pakketten in die je met echt geld koopt.

**Gegevensbeveiliging**: verzamelt gegevens: ja (door AdMob). Versleuteld verstuurd: ja. Account: geen.

| Gegeven | Verzameld | Gedeeld | Waarvoor |
|---|---|---|---|
| Locatie bij benadering (via IP-adres) | ja | ja | reclame, analyse, fraudepreventie |
| Interacties met de app | ja | ja | reclame, analyse, fraudepreventie |
| Crashlogs en diagnose | ja | ja | reclame, analyse, fraudepreventie |
| Apparaat- of andere ID's | ja | ja | reclame, analyse, fraudepreventie |

Bron: developers.google.com/admob/android/privacy/play-data-disclosure. Controleer die pagina vlak voor je indient.

## 6. Producten (Te gelde maken, Eenmalige producten)
De id's moeten letterlijk kloppen. Zet elk product op actief.

| id | Naam | Prijs |
|---|---|---|
| `starter` | Startpakket | € 1,99 |
| `friends` | Vriendenpakket | € 4,99 |
| `festival` | Festivalpakket | € 9,99 |
| `vip` | VIP-pakket | € 19,99 |
| `small` | 1000 munten | € 1,99 |
| `medium` | 3000 munten | € 4,99 |
| `large` | 8000 munten | € 9,99 |
| `no_ads` | Geen reclame tussen levels | € 3,99 |

Voeg je eigen Google-account toe als **licentietester**: dan koop je zonder te betalen.

## 7. Testen en uitbrengen
1. **Interne test**: `festival-jam.aab` uploaden en zelf installeren. Probeer een filmpje, een aankoop, opnieuw installeren en de terugknop.
2. **Gesloten test**: een nieuw persoonlijk account moet minstens 12 testers 14 dagen achter elkaar hebben.
3. Daarna **productie** aanvragen. Begin klein, bijvoorbeeld 10% van de spelers.

Bij elke nieuwe upload moet het versienummer omhoog: `CODE=2 tools/build_android.sh`.
