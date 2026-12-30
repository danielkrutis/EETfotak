import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../models/trzba.dart';

/// Lokální úložiště tržeb a fronta neodeslaných zpráv (SQLite).
class TrzbaRepository {
  TrzbaRepository(this._db);

  final Database _db;

  static Future<TrzbaRepository> open({
    String? path,
    DatabaseFactory? factory,
  }) async {
    final f = factory ?? databaseFactory;
    final dbPath = path ?? p.join(await f.getDatabasesPath(), 'eet_trzby.db');
    final db = await f.openDatabase(dbPath,
        options: OpenDatabaseOptions(
            version: 3,
            onUpgrade: (db, from, to) async {
              if (from < 2) await _v2(db);
              if (from < 3) await _v3(db);
            },
            onCreate: (db, _) async {
          await db.execute('''
            CREATE TABLE trzby (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              porad_cis TEXT NOT NULL,
              dat_trzby TEXT NOT NULL,
              castka_hal INTEGER NOT NULL,
              eic TEXT NOT NULL,
              id_jednotky TEXT NOT NULL,
              id_pokl TEXT NOT NULL,
              overeni INTEGER NOT NULL DEFAULT 0,
              stav TEXT NOT NULL,
              pok TEXT,
              chyba_kod INTEGER,
              chyba_text TEXT,
              varovani TEXT,
              pokusy INTEGER NOT NULL DEFAULT 0,
              vytvoreno INTEGER NOT NULL,
              odeslano INTEGER,
              test INTEGER NOT NULL DEFAULT 0,
              transaction_id TEXT
            )''');
          await db.execute('CREATE INDEX idx_trzby_stav ON trzby(stav, id)');
          await _v2(db);
          await _v3(db);
        }));
    return TrzbaRepository(db);
  }

  /// Verze 2: způsob platby a e-mailový doklad.
  static Future<void> _v2(Database db) async {
    await db.execute(
        "ALTER TABLE trzby ADD COLUMN zpusob_platby TEXT NOT NULL DEFAULT 'hotove'");
    await db.execute('ALTER TABLE trzby ADD COLUMN email_zakaznika TEXT');
    await db.execute(
        "ALTER TABLE trzby ADD COLUMN email_stav TEXT NOT NULL DEFAULT 'zadny'");
    await db.execute('ALTER TABLE trzby ADD COLUMN email_chyba TEXT');
  }

  /// Verze 3: fotka dokladu / faktury.
  static Future<void> _v3(Database db) async {
    await db.execute('ALTER TABLE trzby ADD COLUMN foto TEXT');
    await db.execute('ALTER TABLE trzby ADD COLUMN faktura INTEGER NOT NULL DEFAULT 0');
  }

  /// Tržby s dokladem čekajícím na odeslání e-mailem (už mají výsledek z EET).
  Future<List<Trzba>> cekajiciEmaily() async => (await _db.query('trzby',
          where: 'email_stav = ? AND stav IN (?, ?)',
          whereArgs: [
            EmailStav.ceka.name,
            TrzbaStav.odeslano.name,
            TrzbaStav.overeno.name
          ],
          orderBy: 'id'))
      .map(Trzba.fromMap)
      .toList();

  /// Nejstarší tržba čekající ve frontě (EET 2.0: odeslat do 48 h od platby).
  Future<Trzba?> nejstarsiVeFronte() async {
    final r = await _db.query('trzby',
        where: 'stav = ?', whereArgs: [TrzbaStav.fronta.name], orderBy: 'id', limit: 1);
    return r.isEmpty ? null : Trzba.fromMap(r.first);
  }

  /// Vloží novou tržbu a přidělí jí pořadové číslo "rrrr-NNNNNN"
  /// (unikátní v rámci pokladny, odpovídá číslu účtenky).
  Future<Trzba> insertNew(Trzba t) => _db.transaction((txn) async {
        final map = t.toMap()..remove('id');
        map['porad_cis'] = 'TMP';
        final id = await txn.insert('trzby', map);
        final poradCis =
            '${t.casTrzby.year}-${id.toString().padLeft(6, '0')}';
        await txn.update('trzby', {'porad_cis': poradCis},
            where: 'id = ?', whereArgs: [id]);
        return t.copyWith(id: id, poradCis: poradCis);
      });

  Future<void> update(Trzba t) =>
      _db.update('trzby', t.toMap(), where: 'id = ?', whereArgs: [t.id]);

  Future<Trzba?> byId(int id) async {
    final r = await _db.query('trzby', where: 'id = ?', whereArgs: [id]);
    return r.isEmpty ? null : Trzba.fromMap(r.first);
  }

  Future<List<Trzba>> posledni(int n) async => (await _db.query('trzby',
          orderBy: 'id DESC', limit: n))
      .map(Trzba.fromMap)
      .toList();

  /// Fronta k odeslání, nejstarší první.
  Future<List<Trzba>> fronta() async => (await _db.query('trzby',
          where: 'stav = ?', whereArgs: [TrzbaStav.fronta.name], orderBy: 'id'))
      .map(Trzba.fromMap)
      .toList();

  Future<int> pocetVeFronte() async =>
      Sqflite.firstIntValue(await _db.rawQuery(
          'SELECT COUNT(*) FROM trzby WHERE stav = ?',
          [TrzbaStav.fronta.name])) ??
      0;

  Future<void> close() => _db.close();
}
