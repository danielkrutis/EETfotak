import '../services/eet/eet_format.dart';

/// URL testovacího prostředí Playground (Přístupové a provozní informace PG, kap. 2.1).
const playgroundUrl = 'https://pg.trzbyeet.gov.cz/eet/services/EETServiceSOAP/v4';

/// URL produkčního prostředí (Přístupové a provozní informace – produkce v1.2, kap. 2.1).
const produkceUrl = 'https://trzbyeet.gov.cz/eet/services/EETServiceSOAP/v4';

/// Veřejný testovací certifikát FS pro Playground (sada CAEET_Playground_2026_v1,
/// eet.gov.cz → Pro vývojáře → Dokumenty ke stažení). Heslo je součástí sady.
const playgroundCertAsset = 'assets/playground/CZ00000019.p12';
const playgroundCertNazev = 'Testovací certifikát Playground (CZ00000019)';
const playgroundCertHeslo = 'aaaa1111';
const playgroundEic = 'CZ00000019';

class EetSettings {
  const EetSettings({
    required this.nazevPoplatnika,
    required this.ico,
    required this.adresaSidla,
    required this.adresaProvozovny,
    required this.eic,
    required this.idJednotky,
    required this.idPokl,
    this.p12Path,
    this.p12Nazev,
    this.p12Heslo = '',
    this.url = produkceUrl,
    this.overovaciMod = false,
    this.qrUcet = '',
    this.qrMena = 'CZK',
    this.qrZprava = '',
    this.emailFirmy = '',
    this.emailKopie = true,
    this.smtpServer = 'smtp.seznam.cz',
    this.smtpPort = 465,
    this.smtpHeslo = '',
    this.predmetPlneni = '',
    this.sazbaDph = 21,
    this.platceDph = false,
  });

  /// Prázdné nastavení před průvodcem prvním spuštěním.
  static const vychozi = EetSettings(
    nazevPoplatnika: '',
    ico: '',
    adresaSidla: '',
    adresaProvozovny: '',
    eic: '',
    // Číslo evidenční jednotky přiděluje FS na portálu MOJE daně (DIS+).
    idJednotky: '',
    idPokl: 'POKLADNA-1',
  );

  final String nazevPoplatnika;
  final String ico;
  final String adresaSidla;
  final String adresaProvozovny;

  /// DIČ / EIČ poplatníka (eic_popl).
  final String eic;

  /// ID provozovny = označení evidenční jednotky (id_jednotky).
  final String idJednotky;

  /// ID pokladny (id_pokl).
  final String idPokl;

  final String? p12Path;
  final String? p12Nazev;
  final String p12Heslo;
  final String url;

  /// Ověřovací mód (overeni="true"): tržby se neevidují, jen se ověří spojení.
  final bool overovaciMod;

  /// Účet pro QR platby (české číslo účtu nebo IBAN), měna a zpráva pro příjemce.
  final String qrUcet;
  final String qrMena;
  final String qrZprava;

  /// E-mailové doklady: schránka firmy (odesílatel a příjemce kopie) a SMTP.
  final String emailFirmy;
  final bool emailKopie;
  final String smtpServer;
  final int smtpPort;
  final String smtpHeslo;

  /// Údaje dokladu (§ 29–30a zákona o DPH): předmět plnění a sazba daně v %.
  final String predmetPlneni;
  final int sazbaDph;

  /// Plátce DPH vystavuje zjednodušený daňový doklad; neplátce jen doklad o přijetí platby.
  final bool platceDph;

  /// Průvodce prvním spuštěním je hotový (vyplněný název a IČO).
  bool get zalozeno => nazevPoplatnika.trim().isNotEmpty && ico.trim().isNotEmpty;

  bool get emailNastaven => emailFirmy.contains('@') && smtpHeslo.isNotEmpty;

  bool get isPlayground => url.contains('pg.trzbyeet.gov.cz');

  /// Testovací režim: odesílá se na Playground s testovacím certifikátem FS.
  bool get testovaciRezim => p12Nazev == playgroundCertNazev;

  /// Seznam chybějících / neplatných údajů (prázdný = lze odesílat).
  List<String> problemy() => [
        if (!isValidEic(eic)) 'DIČ / EIČ poplatníka (tvar CZ + 8 až 10 číslic)',
        if (!isValidIdJednotky(idJednotky)) 'ID provozovny (číslo evidenční jednotky)',
        if (!isValidIdPokl(idPokl)) 'ID pokladny (1–20 znaků A–Z, 0–9, . , : ; / # - _)',
        if (p12Path == null) 'Certifikát .p12',
        if (p12Heslo.isEmpty) 'Heslo k certifikátu',
        if (!url.startsWith('https://')) 'Adresa služby EET (https)',
      ];

  EetSettings copyWith({
    String? nazevPoplatnika,
    String? ico,
    String? adresaSidla,
    String? adresaProvozovny,
    String? eic,
    String? idJednotky,
    String? idPokl,
    String? p12Path,
    String? p12Nazev,
    String? p12Heslo,
    String? url,
    bool? overovaciMod,
    String? qrUcet,
    String? qrMena,
    String? qrZprava,
    String? emailFirmy,
    bool? emailKopie,
    String? smtpServer,
    int? smtpPort,
    String? smtpHeslo,
    String? predmetPlneni,
    int? sazbaDph,
    bool? platceDph,
    bool clearP12 = false,
  }) =>
      EetSettings(
        nazevPoplatnika: nazevPoplatnika ?? this.nazevPoplatnika,
        ico: ico ?? this.ico,
        adresaSidla: adresaSidla ?? this.adresaSidla,
        adresaProvozovny: adresaProvozovny ?? this.adresaProvozovny,
        eic: eic ?? this.eic,
        idJednotky: idJednotky ?? this.idJednotky,
        idPokl: idPokl ?? this.idPokl,
        p12Path: clearP12 ? null : (p12Path ?? this.p12Path),
        p12Nazev: clearP12 ? null : (p12Nazev ?? this.p12Nazev),
        p12Heslo: p12Heslo ?? this.p12Heslo,
        url: url ?? this.url,
        overovaciMod: overovaciMod ?? this.overovaciMod,
        qrUcet: qrUcet ?? this.qrUcet,
        qrMena: qrMena ?? this.qrMena,
        qrZprava: qrZprava ?? this.qrZprava,
        emailFirmy: emailFirmy ?? this.emailFirmy,
        emailKopie: emailKopie ?? this.emailKopie,
        smtpServer: smtpServer ?? this.smtpServer,
        smtpPort: smtpPort ?? this.smtpPort,
        smtpHeslo: smtpHeslo ?? this.smtpHeslo,
        predmetPlneni: predmetPlneni ?? this.predmetPlneni,
        sazbaDph: sazbaDph ?? this.sazbaDph,
        platceDph: platceDph ?? this.platceDph,
      );
}
