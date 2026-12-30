import 'dart:convert';

enum TrzbaStav {
  /// Čeká ve frontě na odeslání (nové, bez spojení, dočasná chyba).
  fronta,

  /// Přijato systémem EET, máme POK.
  odeslano,

  /// Odesláno v ověřovacím módu, kód 0 (tržba nebyla zaevidována).
  overeno,

  /// Odmítnuto kritickou chybou; vyžaduje zásah (oprava nastavení) a ruční opakování.
  chyba,
}

enum ZpusobPlatby { hotove, qr }

/// Stav e-mailového dokladu.
enum EmailStav { zadny, ceka, odeslano, chyba }

/// Evidovaná tržba. Položky datové zprávy (eic, id_jednotky, id_pokl,
/// porad_cis, dat_trzby, celk_trzba) se po vytvoření nemění, aby opakované
/// zaslání bylo zasláním téže tržby (Popis datového rozhraní, kap. 4).
class Trzba {
  const Trzba({
    this.id,
    required this.poradCis,
    required this.datTrzby,
    required this.castkaHal,
    required this.eic,
    required this.idJednotky,
    required this.idPokl,
    required this.overeni,
    this.stav = TrzbaStav.fronta,
    this.pok,
    this.chybaKod,
    this.chybaText,
    this.varovani = const [],
    this.pokusy = 0,
    required this.vytvoreno,
    this.odeslano,
    this.test = false,
    this.transactionId,
    this.zpusobPlatby = ZpusobPlatby.hotove,
    this.emailZakaznika,
    this.emailStav = EmailStav.zadny,
    this.emailChyba,
    this.foto,
    this.faktura = false,
  });

  final int? id;
  final String poradCis;

  /// dat_trzby přesně tak, jak jde do zprávy (rrrr-mm-ddThh:mm:ss±hh:mm).
  final String datTrzby;
  final int castkaHal;
  final String eic;
  final String idJednotky;
  final String idPokl;
  final bool overeni;
  final TrzbaStav stav;
  final String? pok;
  final int? chybaKod;
  final String? chybaText;
  final List<String> varovani;
  final int pokusy;
  final DateTime vytvoreno;
  final DateTime? odeslano;

  /// Odpověď z neprodukčního prostředí (POK není platný).
  final bool test;
  final String? transactionId;
  final ZpusobPlatby zpusobPlatby;

  /// E-mail zákazníka pro elektronický doklad (zadáním souhlasí s el. podobou, § 26 ZDPH).
  final String? emailZakaznika;
  final EmailStav emailStav;
  final String? emailChyba;

  /// Fotka naskenovaného dokladu / faktury (přikládá se k e-mailu).
  final String? foto;

  /// Platba k vystavené faktuře (e-mail je potvrzení o úhradě, ne nový doklad).
  final bool faktura;

  DateTime get casTrzby => DateTime.parse(datTrzby).toLocal();

  Trzba copyWith({
    int? id,
    String? poradCis,
    TrzbaStav? stav,
    String? pok,
    int? chybaKod,
    String? chybaText,
    List<String>? varovani,
    int? pokusy,
    DateTime? odeslano,
    bool? test,
    String? transactionId,
    String? emailZakaznika,
    EmailStav? emailStav,
    String? emailChyba,
    bool clearChyba = false,
    bool clearEmailChyba = false,
  }) =>
      Trzba(
        id: id ?? this.id,
        poradCis: poradCis ?? this.poradCis,
        datTrzby: datTrzby,
        castkaHal: castkaHal,
        eic: eic,
        idJednotky: idJednotky,
        idPokl: idPokl,
        overeni: overeni,
        stav: stav ?? this.stav,
        pok: pok ?? this.pok,
        chybaKod: clearChyba ? null : (chybaKod ?? this.chybaKod),
        chybaText: clearChyba ? null : (chybaText ?? this.chybaText),
        varovani: varovani ?? this.varovani,
        pokusy: pokusy ?? this.pokusy,
        vytvoreno: vytvoreno,
        odeslano: odeslano ?? this.odeslano,
        test: test ?? this.test,
        transactionId: transactionId ?? this.transactionId,
        zpusobPlatby: zpusobPlatby,
        emailZakaznika: emailZakaznika ?? this.emailZakaznika,
        emailStav: emailStav ?? this.emailStav,
        emailChyba: clearEmailChyba ? null : (emailChyba ?? this.emailChyba),
        foto: foto,
        faktura: faktura,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'porad_cis': poradCis,
        'dat_trzby': datTrzby,
        'castka_hal': castkaHal,
        'eic': eic,
        'id_jednotky': idJednotky,
        'id_pokl': idPokl,
        'overeni': overeni ? 1 : 0,
        'stav': stav.name,
        'pok': pok,
        'chyba_kod': chybaKod,
        'chyba_text': chybaText,
        'varovani': jsonEncode(varovani),
        'pokusy': pokusy,
        'vytvoreno': vytvoreno.millisecondsSinceEpoch,
        'odeslano': odeslano?.millisecondsSinceEpoch,
        'test': test ? 1 : 0,
        'transaction_id': transactionId,
        'zpusob_platby': zpusobPlatby.name,
        'email_zakaznika': emailZakaznika,
        'email_stav': emailStav.name,
        'email_chyba': emailChyba,
        'foto': foto,
        'faktura': faktura ? 1 : 0,
      };

  factory Trzba.fromMap(Map<String, Object?> m) => Trzba(
        id: m['id'] as int?,
        poradCis: m['porad_cis'] as String,
        datTrzby: m['dat_trzby'] as String,
        castkaHal: m['castka_hal'] as int,
        eic: m['eic'] as String,
        idJednotky: m['id_jednotky'] as String,
        idPokl: m['id_pokl'] as String,
        overeni: m['overeni'] == 1,
        stav: TrzbaStav.values.byName(m['stav'] as String),
        pok: m['pok'] as String?,
        chybaKod: m['chyba_kod'] as int?,
        chybaText: m['chyba_text'] as String?,
        varovani: (jsonDecode(m['varovani'] as String? ?? '[]') as List)
            .cast<String>(),
        pokusy: m['pokusy'] as int,
        vytvoreno:
            DateTime.fromMillisecondsSinceEpoch(m['vytvoreno'] as int),
        odeslano: m['odeslano'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(m['odeslano'] as int),
        test: m['test'] == 1,
        transactionId: m['transaction_id'] as String?,
        zpusobPlatby: ZpusobPlatby.values
            .byName(m['zpusob_platby'] as String? ?? ZpusobPlatby.hotove.name),
        emailZakaznika: m['email_zakaznika'] as String?,
        emailStav:
            EmailStav.values.byName(m['email_stav'] as String? ?? EmailStav.zadny.name),
        emailChyba: m['email_chyba'] as String?,
        foto: m['foto'] as String?,
        faktura: m['faktura'] == 1,
      );
}
