**Bezplatná open-source aplikace na evidenci tržeb v EET 2.0.** Vyfotíte účtenku, potvrdíte částku a tržba odejde do EET. Bez reklam, bez účtu, bez sběru dat. Co přesně kam odchází, popisuje [README](https://github.com/danielkrutis/EETfotak#kam-co-odchází-a-co-se-nikam-neposílá).

## Ke stažení

- **Android:** `EET-Fotak-…-android-univerzalni.apk` funguje na všech telefonech.
  Menší `arm64` je pro telefony zhruba od roku 2017, `starsi-armv7` pro starší.
  [Návod k instalaci](https://github.com/danielkrutis/EETfotak#instalace-na-android)
- **iPhone / iPad:** `EET-Fotak-…-ios-nepodepsane.ipa` se instaluje přes AltStore nebo Sideloadly,
  [návod je v README](https://github.com/danielkrutis/EETfotak#instalace-na-iphone).

> 🍏 **Na iPhonu je to zatím otrava:** bez placeného účtu u Applu (99 USD ročně) není možná
> normální instalace. Poprvé potřebujete počítač a kabel a podpis platí jen 7 dní
> (AltStore ho obnovuje sám přes Wi-Fi). Verze pro iOS je čerstvá: na iPadu s iPadOS 26.5 jde nainstalovat a spustit,
> odeslání tržby na něm ale ještě ověřené není. Nejdřív ji proto vyzkoušejte v Testovacím režimu.
> **Když bude dost zájemců, rád zaplatím Apple a dám aplikaci do App Storu.**
> Dejte vědět v [Issues](https://github.com/danielkrutis/EETfotak/issues).

Než začnete naostro, vyzkoušejte si aplikaci v **Testovacím režimu** (Nastavení). Odesílá na testovací server Finanční správy a nic se neeviduje.

Kontrolní součty SHA-256 jsou v souborech `SHA256SUMS-*.txt`. Balíčky jsou sestavené přímo z tohoto zdrojového kódu: Android na GitHub Actions, iOS na Codemagicu.

⚠️ Používáte na vlastní odpovědnost, bez záruky. Za evidenci tržeb odpovídá podnikatel.
