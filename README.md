<p align="center"><img src="assets/ikona.png" width="128" alt="EET Foťák"></p>

# EET Foťák

**Bezplatná open-source aplikace pro Android a iPhone na evidenci tržeb v EET 2.0.**
Vyfotíte účtenku z pokladny, aplikace přečte částku, vy ji potvrdíte jedním
tlačítkem a tržba odejde do EET. Když nejde internet, tržba počká ve frontě
v telefonu a odešle se sama.

Nejsme firma a nic neprodáváme. Nemáme žádný server, účet, předplatné, reklamy
ani sběr dat. Aplikace komunikuje jen se státem (Finanční správa, ARES, ČNB)
a s vaší vlastní e-mailovou schránkou. Celý zdrojový kód je tady na GitHubu
a zkontrolovat si ho může kdokoli.

> ⚠️ **Používáte na vlastní odpovědnost.** Je to amatérský projekt bez záruky.
> Za správnou evidenci tržeb odpovídá podnikatel, ne aplikace. Za bezpečí
> telefonu, certifikátu a hesel ručíte sami. Podrobnosti najdete níže.

---

## Obsah

- [Co aplikace umí](#co-aplikace-umí)
- [Kam co odchází a co se nikam neposílá](#kam-co-odchází-a-co-se-nikam-neposílá)
- [Jak to funguje uvnitř](#jak-to-funguje-uvnitř)
- [Instalace na Android](#instalace-na-android)
- [Instalace na iPhone](#instalace-na-iphone)
- [První spuštění](#první-spuštění)
- [Testovací režim (Playground)](#testovací-režim-playground)
- [Bezpečnost: co hlídá aplikace a co musíte hlídat vy](#bezpečnost-co-hlídá-aplikace-a-co-musíte-hlídat-vy)
- [Známá omezení](#známá-omezení)
- [Sestavení ze zdrojového kódu](#sestavení-ze-zdrojového-kódu)
- [Licence a vyloučení odpovědnosti](#licence-a-vyloučení-odpovědnosti)

---

## Co aplikace umí

- **Vyfoť a odešli.** Vyfotíte účtenku z pokladny nebo fakturu a telefon sám
  rozpozná text (OCR, přímo v telefonu). Aplikace v něm najde částku a čas,
  vy je zkontrolujete a potvrdíte. Částku můžete zadat i ručně bez focení.
- **Odeslání do EET 2.0.** Aplikace datovou zprávu podepíše vaším certifikátem
  od Finanční správy a odešle ji na její server. Zpátky dostane POK
  (kód, kterým Finanční správa potvrzuje přijetí tržby).
- **Offline fronta.** Když nejde internet nebo server EET neodpovídá, tržba se
  uloží do fronty v telefonu a odešle se sama, jakmile se spojení obnoví.
  Pokud ve frontě něco leží déle než 48 hodin, aplikace vás varuje.
- **QR platba.** Zadáte částku a zákazník zaplatí naskenováním QR kódu na váš
  účet (standardní český formát QR Platba / SPAYD). Platit jde v CZK nebo
  v EUR. Kurz eura aplikace bere z ČNB.
- **Doklad e-mailem.** Když zákazník zadá e-mail, doklad mu přijde
  z **vaší vlastní** e-mailové schránky (Seznam, Gmail, firemní…), kterou si zadáte v Nastavení. Autoři aplikace žádný poštovní server nemají a přes nás nic neteče. Kopii můžete dostávat i vy.
  K dokladu jde přiložit fotku faktury.
- **Plátce i neplátce DPH.** Neplátce dostane „Doklad o přijetí platby“.
  Plátce dostane zjednodušený daňový doklad se sazbou DPH (do 10 000 Kč).
  K platbě faktury aplikace vystaví „Potvrzení o přijetí platby k faktuře“.
- **Údaje o firmě z ARES.** Stačí zadat IČO. Název, sídlo a DIČ se doplní
  z veřejného rejstříku.
- **Testovací režim.** Vše si vyzkoušíte nanečisto na testovacím serveru
  Finanční správy s jejím veřejným testovacím certifikátem. Vlastní certifikát
  k tomu nepotřebujete.
- **Vtipné hlášky při odesílání** („příspěvek na pávy“ apod.). V nastavení se
  dají vypnout.

---

## Kam co odchází a co se nikam neposílá

Tohle je nejdůležitější část, proto ji popisujeme úplně. Aplikace se připojuje
**jen** na adresy z této tabulky. Ověřit si to můžete ve zdrojovém kódu ve
složce [`lib/`](lib/), třeba hledáním `https://`.

| Kam | Kdy | Co se posílá | Proč |
|---|---|---|---|
| **Finanční správa – EET**: `trzbyeet.gov.cz` (ostrý provoz) nebo `pg.trzbyeet.gov.cz` (testovací) | při odeslání tržby | Datová zpráva EET: vaše DIČ, označení provozovny a pokladny, pořadové číslo dokladu, datum, čas a částka. K ní elektronický podpis a **veřejná** část vašeho certifikátu. | Zákonná povinnost, kvůli které aplikace existuje |
| **ARES**: `ares.gov.cz` | jen po ťuknutí na „Načíst z ARES“ | jen IČO, které zadáte | Doplnění názvu, sídla a DIČ z veřejného rejstříku |
| **ČNB**: `cnb.cz` | jen u QR platby v eurech | nic, jen se stáhne veřejný kurzovní lístek | Přepočet EUR na CZK |
| **Vaše vlastní e-mailová schránka** (SMTP, který si každý uživatel nastaví sám, např. Seznam nebo Gmail; autoři aplikace žádný nemají) | jen při posílání dokladu e-mailem | doklad, adresa zákazníka, případně fotka faktury | Doručení dokladu zákazníkovi a kopie vám |

**Co se nikam neposílá:**

- **Váš certifikát a jeho soukromý klíč nikdy neopustí telefon.** Podepisuje se
  přímo v telefonu. Ven jde jen hotový podpis a veřejná část certifikátu,
  stejně jako u jakékoli jiné pokladny.
- **Heslo k certifikátu a heslo k e-mailu** zůstávají v zabezpečeném úložišti
  telefonu (Android Keystore / iOS Keychain) a nikam se neposílají.
- **Fotky účtenek** se zpracují v telefonu a nikam se nenahrávají. Výjimkou je
  fotka faktury, kterou sami přiložíte k e-mailu.
- **Historie tržeb** je jen v databázi v telefonu.
- **Žádná analytika, reklamy, sledování, hlášení pádů do cloudu, „telemetrie“
  ani přihlašování.** Nemáme žádný server. I kdybychom chtěli data sbírat,
  neměli bychom je kam ukládat.

**Upřímná poznámka k rozpoznávání textu:** OCR zajišťuje knihovna Google ML Kit.
Běží celá offline v telefonu a obrázky ani rozpoznaný text nikam neposílá.
Google ale u ML Kitu uvádí, že knihovna může odesílat anonymní technické
statistiky o svém používání (výkon, chyby). Fotky ani text v nich nejsou.
Pokud vám vadí i to, zadávejte částky ručně. Bez focení se ML Kit vůbec
nespustí.

**Zálohy:** na Androidu má aplikace vypnuté automatické zálohování do cloudu
(`allowBackup="false"`). Data se tedy nedostanou ani do záloh Google.

---

## Jak to funguje uvnitř

Tato část je pro ty, kdo chtějí vědět víc. K používání ji číst nemusíte.

### Cesta jedné tržby

```
 📷 fotka účtenky
      │  Google ML Kit (offline, v telefonu)
      ▼
 rozpoznaný text ──► nalezení částky a času (regulární výrazy)
      │
      ▼
 ✋ potvrzení uživatelem (vždy – nic se neodešle samo)
      │
      ▼
 sestavení datové zprávy EET 2.0 (XML/SOAP)
      │  podpis RSA-SHA256 soukromým klíčem z vašeho .p12
      │  (Android: java.security / iOS: Security.framework – v telefonu)
      ▼
 HTTPS ──► server Finanční správy ──► POK zpět
      │
      └── nejde to? ──► fronta v SQLite v telefonu ──► opakování později
```

### Kde jsou data uložena (vše jen v telefonu)

| Co | Kde |
|---|---|
| Certifikát `.p12` | kopie v soukromé složce aplikace, kam jiné aplikace nemají přístup |
| Heslo k certifikátu, heslo k SMTP | `flutter_secure_storage` → Android Keystore / iOS Keychain |
| Nastavení (firma, účet pro QR, e-mail…) | soukromé nastavení aplikace (SharedPreferences / NSUserDefaults) |
| Tržby, kódy POK, fronta | SQLite databáze v soukromé složce aplikace |

Když aplikaci odinstalujete, zmizí i data. **Oficiální evidence tržeb je na
portálu Finanční správy**, proto ho občas zkontrolujte.

### Technika

- Aplikace je napsaná ve Flutteru (Dart), jeden kód slouží pro Android i iOS.
- Zpráva EET 2.0 se podepisuje podle WS-Security / XML-DSig
  (`rsa-sha256`, exkluzivní kanonizace).
- Samotný podpis dělá nativní kód v telefonu, viz
  [`MainActivity.kt`](android/app/src/main/kotlin/cz/eetfotak/app/MainActivity.kt)
  a [`AppDelegate.swift`](ios/Runner/AppDelegate.swift). Soukromý klíč se tak
  do kódu v Dartu vůbec nedostane.
- Odesílání najdete v [`lib/services/eet/`](lib/services/eet/), frontu
  v [`lib/services/`](lib/services/).
- Testy jsou v [`test/`](test/). Mimo jiné ověřují podpis s veřejným testovacím
  certifikátem Finanční správy.

### Oprávnění

- **Android:** internet a stav sítě (kvůli frontě). Fotoaparát a fotky aplikace
  používá přes systémový výběr, trvalý přístup ke galerii nemá.
- **iPhone:** fotoaparát a fotky. Aplikace se na ně zeptá, až je poprvé
  potřebuje.

---

## Instalace na Android

1. Na stránce [**Releases**](../../releases/latest) stáhněte
   `EET-Fotak-…-android-univerzalni.apk`. Pokud víte, co děláte, stačí menší
   verze `arm64`. Pro velmi staré telefony je `starsi-armv7`.
2. Otevřete stažený soubor. Android se zeptá, zda povolit instalaci z neznámých
   zdrojů (třeba pro Chrome). Povolte ji.
3. **Google Play Protect** může upozornit, že aplikaci nezná. Neznamená to, že
   je škodlivá, jen není v Obchodě Play. Zvolte *Podrobnosti → Přesto
   nainstalovat*.
4. Aktualizace: stáhněte novější APK a nainstalujte ho přes starou verzi.
   Data zůstanou, protože všechna vydání jsou podepsaná stejným klíčem.

**Jak ověřit, že soubor nikdo nepodvrhl:** ke každému vydání patří soubor
`SHA256SUMS-android.txt`. Kontrolní součet staženého souboru zjistíte na
Windows příkazem `certutil -hashfile soubor.apk SHA256`, na Linuxu nebo Macu
příkazem `sha256sum`. Musí se shodovat se součtem v tomto souboru.
Balíčky pro Android veřejně sestavuje GitHub Actions přímo z tohoto kódu, viz
[`.github/workflows/release.yml`](.github/workflows/release.yml). Záznam
každého sestavení je veřejně vidět v záložce *Actions*.

## Instalace na iPhone

### Upřímně předem: na iPhonu je to zatím otrava

Na Androidu si aplikaci stáhnete a nainstalujete, hotovo. Apple to nedovolí.
Aplikace se na iPhone nebo iPad smí dostat jen z App Storu, nebo když ji
podepíšete svým Apple ID **z počítače**. Do App Storu (a do TestFlightu, kde
by stačilo ťuknout na odkaz) se dá jen s placeným vývojářským účtem za
**99 USD ročně**, a to včetně bezplatných aplikací.

Pro bezplatný hobby projekt to zatím neplatíme. Pro vás to znamená:

- **Poprvé potřebujete počítač a kabel.** Pak už to jde přes Wi-Fi.
- **Podpis s bezplatným Apple ID platí jen 7 dní.** Pak aplikace přestane
  startovat a je potřeba ji podepsat znovu. AltStore to dělá sám na pozadí,
  když je počítač zapnutý a ve stejné Wi-Fi. Data v aplikaci zůstávají.
- **Verze pro iOS je zatím málo vyzkoušená.** Na iPadu s iPadOS 26.5
  prošlo odeslání zkušební tržby na testovací server, na iPhonu ji zatím
  nikdo nezkoušel.

> 🍏 **Když bude dost zájemců, rád zaplatím Apple a dám aplikaci do App Storu.**
> Pak se bude instalovat normálně jedním ťuknutím. Jestli o to stojíte, dejte
> 👍 nebo napište do [Issues](../../issues) („Chci EET Foťák v App Storu“).
> Pomůže i zpráva, že vám verze nainstalovaná podle návodu níže funguje
> (nebo nefunguje).

### Postup (Windows nebo Mac)

Na stránce [Releases](../../releases/latest) je **nepodepsaný** balíček
`EET-Fotak-…-ios-nepodepsane.ipa`, který si podepíšete svým Apple ID
(stačí bezplatné):

1. Na počítač nainstalujte [**AltStore**](https://altstore.io), který umí
   automaticky obnovovat podpis, nebo jednodušší
   [**Sideloadly**](https://sideloadly.io). Na Windows k nim patří
   iTunes a iCloud **staženy z webu Applu, ne z Microsoft Storu**.
2. Připojte iPhone kabelem, potvrďte *Důvěřovat tomuto počítači* a v programu
   vyberte stažené `.ipa`. V iTunes rovnou zapněte *Synchronizovat přes Wi-Fi*,
   aby příště nebyl kabel potřeba.
3. Přihlaste se svým Apple ID. Program aplikaci podepíše a nahraje do telefonu.
   Apple ID slouží jen k podpisu u Applu, my ho nevidíme.
4. V iPhonu otevřete *Nastavení → Obecné → Správa VPN a zařízení* a nastavte,
   že svému Apple ID jako vývojáři důvěřujete. Na iOS 16 a novějších ještě
   zapněte *Nastavení → Soukromí a zabezpečení → Režim pro vývojáře*.
5. V aplikaci zapněte v Nastavení **Testovací režim** a zkuste odeslat
   zkušební tržbu. Když se objeví POK, funguje všechno včetně podpisu.
6. Po 7 dnech: AltStore podpis obnoví sám. Se Sideloadly stačí zopakovat
   krok 2 (přes Wi-Fi, bez kabelu).

Aplikace potřebuje **iOS 15.5** nebo novější.

---

## První spuštění

1. Aplikace vás přivítá průvodcem s údaji o podnikateli. Zadejte IČO a ťukněte
   na **Načíst z ARES**. Zkontrolujte název, sídlo a provozovnu, napište, co
   prodáváte, a zaškrtněte, zda jste plátce DPH.
2. V **Nastavení** vyberte svůj certifikát pro EET (soubor `.p12`, který jste
   si vygenerovali na portálu Finanční správy) a zadejte k němu heslo. Doplňte
   označení provozovny a pokladny podle své registrace.
3. Pokud chcete, nastavte číslo účtu pro QR platby a e-mail (SMTP) pro posílání
   dokladů. U Seznamu nebo Gmailu obvykle místo běžného hesla potřebujete
   *heslo pro aplikace*.
4. Než začnete naostro, vyzkoušejte vše v **testovacím režimu**.

Jak získat certifikát a zaregistrovat provozovnu, popisuje Finanční správa na
[etrzby.cz](https://www.etrzby.cz) a na svém daňovém portálu.

## Testovací režim (Playground)

V Nastavení zapněte **Testovací režim (Playground)**. Aplikace pak:

- posílá data na **testovací** server Finanční správy `pg.trzbyeet.gov.cz`,
- používá **veřejný testovací certifikát**, který Finanční správa zveřejňuje
  pro vývojáře (je přibalený v aplikaci a i jeho heslo je veřejné),
- nic neeviduje naostro, takže to nemá žádné daňové následky.

Vyzkoušíte si tak focení, frontu, e-maily i QR kódy, aniž byste cokoli
skutečně odeslali. Po vypnutí testovacího režimu se aplikace vrátí na ostrý
server a váš certifikát.

---

## Bezpečnost: co hlídá aplikace a co musíte hlídat vy

**Co zajišťuje aplikace:**

- soukromý klíč používá jen v telefonu a nikam ho neposílá,
- hesla drží v systémovém zabezpečeném úložišti,
- komunikuje jen šifrovaně (HTTPS, SMTP přes SSL/TLS),
- nemá žádný vlastní server, takže nemáme co ztratit ani vyzradit,
- na Androidu má vypnuté cloudové zálohy.

**Za co odpovídáte vy:**

- **Zámek telefonu.** Kdo má váš odemčený telefon, může odesílat tržby vaším
  jménem a vidí jejich historii. Používejte PIN, otisk prstu nebo obličej.
- **Certifikát.** Soubor `.p12` ani heslo k němu nikomu neposílejte. Když
  telefon ztratíte, certifikát na portálu Finanční správy **zneplatněte**
  a vytvořte si nový.
- **Odkud aplikaci stahujete.** Stahujte jen z této stránky
  (`github.com/danielkrutis/EETfotak`) a ověřte kontrolní součet. Upravená kopie
  z jiného webu může dělat cokoli.
- **Správnost evidence.** Před odesláním vždy zkontrolujte částku. Občas se
  podívejte, jestli ve frontě nic nečeká, a porovnejte tržby s portálem
  Finanční správy. Odpovědnost vůči úřadům nesete vy, ne aplikace.
- **E-mailový účet.** Doklady odcházejí z vaší schránky pod vaším jménem.
- **Aktualizace** telefonu i aplikace.

Bezpečnostní chybu nahlaste v [Issues](../../issues). Pokud je vážná, napište
nejdřív jen to, že jste ji našli, bez podrobností.

---

## Známá omezení

Píšeme je otevřeně, ať víte, do čeho jdete:

- **Elektronický podpis v odpovědi serveru EET se zatím neověřuje.** Aplikace
  spoléhá na to, že HTTPS spojení (ověřené systémem telefonu) vede opravdu na
  server Finanční správy, a POK z odpovědi uloží tak, jak přišel.
- **Verze pro iPhone a iPad je zatím málo vyzkoušená.** Na iPadu
  prošlo odeslání zkušební tržby, na iPhonu ji zatím nikdo nezkoušel. Sestavuje
  se na Codemagicu podle souboru [`codemagic.yaml`](codemagic.yaml). Uvítáme
  zpětnou vazbu.
- **OCR se může splést**, hlavně u zmačkaných nebo vybledlých účtenek. Proto
  částku vždy potvrzujete vy.
- Jeden telefon eviduje **jednu provozovnu a jednu pokladnu**. Pro víc pokladen
  použijte víc telefonů, každý s jiným označením pokladny.
- Pravidla EET 2.0 (platí od 1. 1. 2027) jsme nastudovali z veřejných materiálů
  Finanční správy, ale **nejsme daňoví poradci**. V nejasných případech platí
  zákon a pokyny Finanční správy, ne tato aplikace.

---

## Sestavení ze zdrojového kódu

Nevěříte hotovým balíčkům? To je v pořádku, sestavte si aplikaci sami:

```bash
# Flutter 3.29.x; pro Android navíc Android SDK a JDK 17
git clone https://github.com/danielkrutis/EETfotak.git
cd EETfotak
flutter pub get
flutter test                          # testy
flutter build apk --release           # Android
flutter build ios --release           # iPhone (jen na Macu)
```

Bez souboru `android/key.properties` se APK podepíše vývojovým klíčem. Takové
APK nejde nainstalovat přes oficiální vydání ani naopak. Nejdřív je proto
potřeba starou verzi odinstalovat, a tím se smažou i její data.

Pomoc je vítaná. Chyby a nápady pište do [Issues](../../issues), opravy
posílejte jako pull request.

---

## Licence a vyloučení odpovědnosti

Licence [MIT](LICENSE): aplikaci smíte používat, upravovat a šířit, i komerčně.

**Software se poskytuje „tak, jak je“, bez jakékoli záruky.** Autoři
neodpovídají za škody, pokuty, doměrky daně ani ztrátu dat, které by vznikly
jeho používáním. Za evidenci tržeb a plnění povinností vůči Finanční správě
odpovídá podnikatel.

Projekt nemá nic společného s Finanční správou ČR ani s jiným úřadem.
Vtipné hlášky jsou satira a dají se vypnout. Firma „AGROČERT, a.s.“ v testech
je smyšlená.
