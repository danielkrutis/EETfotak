import 'dart:io';

import 'package:intl/intl.dart';
import 'package:mailer/mailer.dart';
import 'package:mailer/smtp_server.dart';

import '../models/eet_settings.dart';
import '../models/trzba.dart';
import 'eet/eet_format.dart';

class MailException implements Exception {
  MailException(this.message);
  final String message;
  @override
  String toString() => message;
}

final _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[A-Za-z]{2,}$');
bool isValidEmail(String v) => _emailRe.hasMatch(v.trim());

/// Zjednodušený daňový doklad lze vystavit do 10 000 Kč (§ 30 ZDPH).
const limitZjednodusenehoDokladu = 1000000; // haléře

/// Text dokladu (shodný pro e-mail i zobrazení). Obsahuje náležitosti
/// zjednodušeného daňového dokladu: označení a DIČ plátce, evidenční číslo,
/// předmět plnění, datum, sazbu daně a celkovou částku (§ 29, § 30a ZDPH).
class ReceiptText {
  ReceiptText(this.t, this.s);
  final Trzba t;
  final EetSettings s;

  bool get zjednoduseny => t.castkaHal <= limitZjednodusenehoDokladu;

  String get typ => t.faktura
      ? 'Potvrzení o přijetí platby k faktuře'
      : !s.platceDph
          ? 'Doklad o přijetí platby'
          : zjednoduseny
      ? 'Zjednodušený daňový doklad'
      : 'Doklad o přijetí platby (nad 10 000 Kč vystavte fakturu)';

  String get predmet =>
      'Doklad ${t.poradCis} – ${s.nazevPoplatnika} – ${formatCastkaCz(t.castkaHal)}';

  List<(String, String)> get radky => [
        ('Doklad č.', t.poradCis),
        ('Datum vystavení a plnění',
            DateFormat('d. M. y HH:mm', 'cs_CZ').format(t.casTrzby)),
        if (!t.faktura && s.predmetPlneni.trim().isNotEmpty) ('Předmět plnění', s.predmetPlneni),
        if (!t.faktura && s.platceDph) ('Sazba DPH', '${s.sazbaDph} %'),
        if (!t.faktura && !s.platceDph) ('DPH', 'nejsem plátce DPH'),
        if (t.faktura) ('Faktura', 'v příloze (sken)'),
        (s.platceDph ? 'Celkem k úhradě (vč. DPH)' : 'Celkem k úhradě', formatCastkaCz(t.castkaHal)),
        ('Způsob platby',
            t.zpusobPlatby == ZpusobPlatby.qr ? 'QR platba (převodem)' : 'hotově'),
        ('Provozovna', '${s.adresaProvozovny} (č. ${t.idJednotky})'),
        ('Pokladna', t.idPokl),
        if (t.pok != null) ('POK (EET)', t.pok!),
        if (t.stav == TrzbaStav.overeno) ('EET', 'ověřovací mód – neevidováno'),
        if (t.test) ('Upozornění', 'testovací prostředí EET – POK není platný'),
      ];

  String get text => [
        typ.toUpperCase(),
        s.nazevPoplatnika,
        'Sídlo: ${s.adresaSidla}',
        s.platceDph ? 'IČO ${s.ico}, DIČ ${t.eic}' : 'IČO ${s.ico}',
        '',
        for (final (k, v) in radky) '$k: $v',
        '',
        'Děkujeme za návštěvu!',
      ].join('\n');

  String _esc(String v) => v
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  String get html => '''
<div style="font-family:Arial,sans-serif;max-width:440px">
<div style="color:#2B7BC0;font-size:13px;text-transform:uppercase">${_esc(typ)}</div>
<h2 style="color:#1B3A6B;margin:4px 0">${_esc(s.nazevPoplatnika)}</h2>
<div style="color:#555">Sídlo: ${_esc(s.adresaSidla)}<br>IČO ${_esc(s.ico)}${s.platceDph ? ', DIČ ${_esc(t.eic)}' : ''}</div>
<table style="margin-top:16px;border-collapse:collapse;width:100%">
${radky.map((r) => '<tr><td style="padding:4px 8px 4px 0;color:#555">${_esc(r.$1)}</td>'
          '<td style="padding:4px 0;${r.$1.startsWith('Celkem') ? 'font-size:20px;font-weight:bold' : ''}">${_esc(r.$2)}</td></tr>').join('\n')}
</table>
<p style="margin-top:16px">Děkujeme za návštěvu!</p>
</div>''';
}

/// Odesílání dokladu e-mailem přes SMTP schránky podnikatele.
abstract class ReceiptMailer {
  Future<void> poslat(Trzba t, EetSettings s);
}

class SmtpReceiptMailer implements ReceiptMailer {
  @override
  Future<void> poslat(Trzba t, EetSettings s) async {
    final komu = <String>[
      if (t.emailZakaznika != null && isValidEmail(t.emailZakaznika!))
        t.emailZakaznika!.trim(),
    ];
    final kopie = s.emailKopie && isValidEmail(s.emailFirmy);
    if (komu.isEmpty && !kopie) return;
    if (s.smtpHeslo.isEmpty) {
      throw MailException('Chybí heslo k vašemu e-mailu (Nastavení)');
    }

    final r = ReceiptText(t, s);
    final msg = Message()
      ..from = Address(s.emailFirmy, s.nazevPoplatnika)
      ..subject = r.predmet
      ..text = r.text
      ..html = r.html;
    // Naskenovaný doklad nebo faktura jde jako příloha.
    final foto = t.foto == null ? null : File(t.foto!);
    if (foto != null && foto.existsSync()) {
      msg.attachments.add(FileAttachment(foto)
        ..fileName = 'doklad_${t.poradCis}.jpg'
        ..contentType = 'image/jpeg');
    }
    if (komu.isEmpty) {
      msg.recipients.add(s.emailFirmy);
    } else {
      msg.recipients.addAll(komu);
      if (kopie) msg.bccRecipients.add(s.emailFirmy);
    }

    final server = SmtpServer(
      s.smtpServer,
      port: s.smtpPort,
      ssl: s.smtpPort == 465,
      username: s.emailFirmy,
      password: s.smtpHeslo,
    );
    try {
      await send(msg, server, timeout: const Duration(seconds: 20));
    } on MailerException catch (e) {
      throw MailException('E-mail neodešel: ${e.message}');
    } catch (e) {
      throw MailException('E-mail neodešel: $e');
    }
  }
}
