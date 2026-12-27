// DSS, version technicien : n° de dossier demandé à chaque connexion sortante,
// et rubrique « Privé » pour les PC de la famille (connexions sans dossier).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/formatter/id_formatter.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/utils/http_service.dart' as http;
import 'package:uuid/uuid.dart';

const Color _kDssMarine = Color(0xFF000457);
const String _kDssPrives = 'dss-prives';
const String _kDssJournal = 'dss-journal';
const String _kDssJeton = 'dss-jeton-gestion';
const String _kDssAdresseGestion =
    'https://gestion.dss-informatique.com/api/assistance/dossiers/';
final RegExp _dssFormatDossier = RegExp(r'^D-\d{8}-\d{3}$');

String _t(String cle) => translate('dss-texte:$cle');

bool dssEstTechnicien() =>
    bind.mainGetBuildinOption(key: 'dss-variante') == 'technicien';

List<String> dssPrives() {
  try {
    final v = bind.mainGetLocalOption(key: _kDssPrives);
    if (v.isEmpty) return [];
    return (jsonDecode(v) as List).map((e) => e.toString()).toList();
  } catch (_) {
    return [];
  }
}

bool dssEstPrive(String id) => dssPrives().contains(id);

Future<void> dssAjouterPrive(String id, {String nom = ''}) async {
  final liste = dssPrives();
  if (!liste.contains(id)) {
    liste.add(id);
    await bind.mainSetLocalOption(key: _kDssPrives, value: jsonEncode(liste));
  }
  if (nom.trim().isNotEmpty) {
    await bind.mainSetPeerAlias(id: id, alias: nom.trim());
  }
  await bind.mainLoadRecentPeers();
}

Future<void> dssRetirerPrive(String id) async {
  final liste = dssPrives();
  if (liste.remove(id)) {
    await bind.mainSetLocalOption(key: _kDssPrives, value: jsonEncode(liste));
    await bind.mainLoadRecentPeers();
  }
}

const String _kDssJournalFins = 'dss-journal-fins';
const String _kDssJournalRefuses = 'dss-journal-refuses';
const String _kDssAdresseJournal =
    'https://gestion.dss-informatique.com/api/assistance/journal';
// Au-delà, une séance sans fin connue (programme fermé brutalement) part sans durée.
const Duration _kDssSeanceMax = Duration(hours: 26);

/// Journal d'une séance sur dossier, en attente d'envoi à DSS Gestion : il part au
/// début (sans durée), puis repart sous le même uid avec la durée à la fin.
Future<void> _dssJournaliser(String id, String dossier, bool verifie) async {
  final journal = _dssLireJournal();
  journal.add({
    'uid': const Uuid().v4(),
    'date': _dssDateGestion(DateTime.now()),
    'id': id.split('@').first.replaceAll(' ', ''),
    'dossier': dossier,
    'poste': (await bind.mainGetMyId()).trim(),
    'duree_s': null,
    'debut_envoye': false,
    'fin_envoyee': false,
  });
  await bind.mainSetLocalOption(key: _kDssJournal, value: jsonEncode(journal));
  unawaited(dssEnvoyerJournal());
}

String _dssDateGestion(DateTime d) =>
    '${d.toUtc().toIso8601String().split('.').first.replaceAll('Z', '')}Z';

/// Fin d'une séance (onglet distant fermé) : notée pour calculer la durée.
/// Appelé depuis la fenêtre distante ; l'envoi se fait depuis la fenêtre principale.
Future<void> dssFinSeances(Iterable<String> peerIds) async {
  if (!dssEstTechnicien() || peerIds.isEmpty) return;
  Map<String, dynamic> fins = {};
  try {
    final v = bind.mainGetLocalOption(key: _kDssJournalFins);
    if (v.isNotEmpty) fins = Map<String, dynamic>.from(jsonDecode(v) as Map);
  } catch (_) {}
  final maintenant = DateTime.now().toUtc().toIso8601String();
  for (final p in peerIds) {
    fins[p.split('@').first] = maintenant;
  }
  await bind.mainSetLocalOption(key: _kDssJournalFins, value: jsonEncode(fins));
}

List<dynamic> _dssLireJournal() {
  try {
    final v = bind.mainGetLocalOption(key: _kDssJournal);
    if (v.isNotEmpty) return jsonDecode(v) as List;
  } catch (_) {}
  return [];
}

/// Anciennes lignes (envoi SSH, sans uid) : complétées pour DSS Gestion, sans durée.
Future<List<dynamic>> _dssMigrerJournal(List<dynamic> journal) async {
  final poste = (await bind.mainGetMyId()).trim();
  for (final e in journal) {
    if (e is Map && e['uid'] == null) {
      e['uid'] = const Uuid().v4();
      final d = DateTime.tryParse('${e['date']}');
      if (d != null) e['date'] = _dssDateGestion(d);
      e['poste'] = poste;
      e['duree_s'] = null;
      e['debut_envoye'] = false;
      e['fin_envoyee'] = false;
      e['sans_fin'] = true;
    }
  }
  return journal;
}

/// Donne leur durée aux séances terminées : la fin notée pour un ID va à la séance
/// la plus récente de cet ID commencée avant elle.
Future<void> _dssAppliquerFins(List<dynamic> journal) async {
  Map<String, dynamic> fins = {};
  try {
    final v = bind.mainGetLocalOption(key: _kDssJournalFins);
    if (v.isNotEmpty) fins = Map<String, dynamic>.from(jsonDecode(v) as Map);
  } catch (_) {}
  if (fins.isEmpty) return;
  final lignes = journal.whereType<Map>().toList()
    ..sort((a, b) => '${b['date']}'.compareTo('${a['date']}'));
  for (final id in fins.keys.toList()) {
    final fin = DateTime.tryParse('${fins[id]}');
    if (fin == null) {
      fins.remove(id);
      continue;
    }
    for (final e in lignes) {
      if (e['id'] != id || e['duree_s'] != null || e['sans_fin'] == true) {
        continue;
      }
      final debut = DateTime.tryParse('${e['date']}');
      if (debut == null || !fin.isAfter(debut)) continue;
      e['duree_s'] = fin.difference(debut).inSeconds.clamp(0, 86400);
      fins.remove(id);
      break;
    }
    // Fin sans séance en attente (séance « Privés » ou déjà partie) : oubliée.
    fins.remove(id);
  }
  await bind.mainSetLocalOption(key: _kDssJournalFins, value: jsonEncode(fins));
}

/// Vrai si une séance sur dossier avec ce PC a commencé et n'est pas terminée
/// (onglet distant encore ouvert), depuis moins de 26 h.
bool dssSeanceEnCours(String id) {
  final cle = id.split('@').first.replaceAll(' ', '');
  DateTime? fin;
  try {
    final v = bind.mainGetLocalOption(key: _kDssJournalFins);
    if (v.isNotEmpty) {
      fin = DateTime.tryParse('${(jsonDecode(v) as Map)[cle] ?? ''}');
    }
  } catch (_) {}
  final limite = DateTime.now().toUtc().subtract(_kDssSeanceMax);
  for (final e in _dssLireJournal().whereType<Map>()) {
    if (e['id'] != cle || e['duree_s'] != null || e['sans_fin'] == true) {
      continue;
    }
    final debut = DateTime.tryParse('${e['date']}');
    if (debut == null || debut.isBefore(limite)) continue;
    if (fin != null && fin.isAfter(debut)) continue;
    return true;
  }
  return false;
}

int dssJournalEnAttente() => _dssLireJournal()
    .whereType<Map>()
    .where((e) => e['debut_envoye'] != true)
    .length;

/// Séances refusées par DSS Gestion ces 30 derniers jours.
int dssJournalRefuses() {
  try {
    final v = bind.mainGetLocalOption(key: _kDssJournalRefuses);
    if (v.isEmpty) return 0;
    final limite = DateTime.now().toUtc().subtract(const Duration(days: 30));
    return (jsonDecode(v) as List)
        .whereType<Map>()
        .where((e) => DateTime.tryParse('${e['date']}')?.isAfter(limite) ?? false)
        .length;
  } catch (_) {}
  return 0;
}

bool _dssEnvoiEnCours = false;
Timer? _dssEnvoiMinuteur;

/// Envoi du journal à DSS Gestion (HTTPS, jeton technicien dsst_). Sans jeton ou
/// sans réseau, rien ne part et le journal attend le prochain essai.
Future<void> dssEnvoyerJournal() async {
  if (!dssEstTechnicien() || _dssEnvoiEnCours) return;
  final jeton = bind.mainGetLocalOption(key: _kDssJeton).trim();
  if (jeton.isEmpty) return;
  _dssEnvoiEnCours = true;
  try {
    final journal = await _dssMigrerJournal(_dssLireJournal());
    await _dssAppliquerFins(journal);
    await bind.mainSetLocalOption(key: _kDssJournal, value: jsonEncode(journal));
    final maintenant = DateTime.now().toUtc();
    final lot = <Map<String, dynamic>>[];
    for (final e in journal.whereType<Map>()) {
      final aEnvoyer = e['debut_envoye'] != true ||
          (e['duree_s'] != null && e['fin_envoyee'] != true);
      if (aEnvoyer && lot.length < 200) {
        lot.add({
          'uid': e['uid'],
          'date': e['date'],
          'id': e['id'],
          'dossier': e['dossier'],
          if ('${e['poste'] ?? ''}'.isNotEmpty) 'poste': e['poste'],
          'duree_s': e['duree_s'],
        });
      }
    }
    final refuses = <Map<String, dynamic>>[];
    if (lot.isNotEmpty) {
      final r = await http.post(Uri.parse(_kDssAdresseJournal),
          headers: {
            'Authorization': 'Bearer $jeton',
            'X-DSS-Jeton': jeton,
            'Content-Type': 'application/json',
          },
          body: jsonEncode({'lignes': lot}));
      if (r.statusCode != 200) return;
      final rep = jsonDecode(r.body);
      final acceptes = <String>{};
      final motifs = <String, String>{};
      if (rep is Map) {
        for (final a in (rep['acceptes'] as List? ?? const [])) {
          acceptes.add(a is Map ? '${a['uid']}' : '$a');
        }
        for (final x in (rep['refuses'] as List? ?? const [])) {
          if (x is Map) motifs['${x['uid']}'] = '${x['motif'] ?? ''}';
        }
      }
      for (final e in journal.whereType<Map>()) {
        final uid = '${e['uid']}';
        if (acceptes.contains(uid)) {
          final avecDuree = e['duree_s'] != null;
          if (e['debut_envoye'] == true || avecDuree) e['fin_envoyee'] = avecDuree;
          e['debut_envoye'] = true;
        } else if (motifs.containsKey(uid)) {
          refuses.add({
            'date': e['date'],
            'id': e['id'],
            'dossier': e['dossier'],
            'motif': motifs[uid],
          });
          e['retirer'] = true;
        }
      }
    }
    // Relire juste avant d'écrire : une séance notée pendant l'envoi reste.
    final parUid = {
      for (final e in journal.whereType<Map>()) '${e['uid']}': e
    };
    final actuel = await _dssMigrerJournal(_dssLireJournal());
    final reste = <dynamic>[];
    for (final e in actuel.whereType<Map>()) {
      final m = parUid['${e['uid']}'] ?? e;
      if (m['retirer'] == true || m['fin_envoyee'] == true) continue;
      final debut = DateTime.tryParse('${m['date']}');
      final sansFin = m['sans_fin'] == true ||
          (debut != null && maintenant.difference(debut) > _kDssSeanceMax);
      if (m['debut_envoye'] == true && m['duree_s'] == null && sansFin) {
        continue;
      }
      reste.add(m);
    }
    await bind.mainSetLocalOption(key: _kDssJournal, value: jsonEncode(reste));
    if (refuses.isNotEmpty) {
      List<dynamic> anciens = [];
      try {
        final v = bind.mainGetLocalOption(key: _kDssJournalRefuses);
        if (v.isNotEmpty) anciens = jsonDecode(v) as List;
      } catch (_) {}
      final tous = [...anciens, ...refuses];
      await bind.mainSetLocalOption(
          key: _kDssJournalRefuses,
          value: jsonEncode(
              tous.length > 50 ? tous.sublist(tous.length - 50) : tous));
    }
  } catch (_) {
    // Réseau ou réponse inattendue : nouvel essai plus tard.
  } finally {
    _dssEnvoiEnCours = false;
  }
}

/// Au démarrage de la version technicien, puis toutes les 5 minutes.
void dssDemarrerEnvoiJournal() {
  if (!dssEstTechnicien() || _dssEnvoiMinuteur != null) return;
  unawaited(dssEnvoyerJournal());
  _dssEnvoiMinuteur = Timer.periodic(
      const Duration(minutes: 5), (_) => unawaited(dssEnvoyerJournal()));
}

const String _kDssAdressePoste =
    'https://gestion.dss-informatique.com/api/assistance/technicien/poste';
const String _kDssEtatPoste = 'dss-etat-poste';
const String _kDssPosteId = 'dss-poste-id';
Timer? _dssPosteMinuteur;
Timer? _dssPosteIdMinuteur;

/// Inscription de ce PC dans la liste des techniciens de DSS Gestion (liste
/// blanche des clients). Garde le dernier état connu : actif, attente, retire, plein.
Future<void> dssEnregistrerPoste() async {
  final jeton = bind.mainGetLocalOption(key: _kDssJeton).trim();
  if (jeton.isEmpty) return;
  final id = (await bind.mainGetMyId()).trim();
  if (!RegExp(r'^[A-Za-z0-9_-]{6,32}$').hasMatch(id)) return;
  try {
    final r = await http.post(Uri.parse(_kDssAdressePoste),
        headers: {
          'Authorization': 'Bearer $jeton',
          'X-DSS-Jeton': jeton,
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'id': id,
          'nom': Platform.localHostname,
          'version': _t('version'),
        }));
    final etat = {200: 'actif', 202: 'attente', 403: 'retire', 409: 'plein'}[
        r.statusCode];
    if (etat != null) {
      await bind.mainSetLocalOption(key: _kDssEtatPoste, value: etat);
      await bind.mainSetLocalOption(key: _kDssPosteId, value: id);
    }
  } catch (_) {}
}

String dssEtatPoste() => bind.mainGetLocalOption(key: _kDssEtatPoste);

/// Au démarrage de la version technicien, puis une fois par jour.
void dssDemarrerEnregistrementPoste() {
  if (!dssEstTechnicien() || _dssPosteMinuteur != null) return;
  unawaited(dssEnregistrerPoste());
  _dssPosteMinuteur = Timer.periodic(
      const Duration(hours: 24), (_) => unawaited(dssEnregistrerPoste()));
  // Nouvel ID (changé à la main ou au premier démarrage de la 1.0.6) :
  // nouvelle inscription dans DSS Gestion sans attendre le lendemain.
  _dssPosteIdMinuteur = Timer.periodic(const Duration(minutes: 1), (_) async {
    final id = (await bind.mainGetMyId()).trim();
    if (id.isNotEmpty && id != bind.mainGetLocalOption(key: _kDssPosteId)) {
      unawaited(dssEnregistrerPoste());
    }
  });
}

/// Existence du dossier dans DSS Gestion : true, false, ou null si la
/// vérification est impossible (pas de jeton, pas de réseau, erreur).
Future<bool?> _dssVerifierDossier(String dossier) async {
  final jeton = bind.mainGetLocalOption(key: _kDssJeton).trim();
  if (jeton.isEmpty) return null;
  try {
    final r =
        await http.get(Uri.parse('$_kDssAdresseGestion$dossier'), headers: {
      'Authorization': 'Bearer $jeton',
      'X-DSS-Jeton': jeton,
    });
    if (r.statusCode != 200) return null;
    final existe = (jsonDecode(r.body) as Map)['existe'];
    return existe is bool ? existe : null;
  } catch (_) {
    return null;
  }
}

class _DssChoix {
  final String dossier;
  final bool verifie;
  const _DssChoix(this.dossier, this.verifie);
}

/// Vrai si la connexion peut partir. Les PC de la rubrique « Privé » passent
/// sans question.
Future<bool> dssDemanderDossier(BuildContext context, String id,
    {bool secondaire = false}) async {
  if (dssEstPrive(id)) return true;
  // Caméra, fichiers, terminal… ouverts pendant une séance déjà notée sur ce PC :
  // même intervention, pas de nouveau n° de dossier ni de nouvelle ligne au journal.
  if (secondaire && dssSeanceEnCours(id)) return true;
  while (true) {
    if (!context.mounted) return false;
    final choix = await showDialog<_DssChoix>(
      context: context,
      builder: (_) => _DssSaisieDossier(id: id),
    );
    if (choix == null) return false;
    if (choix.dossier.isNotEmpty) {
      if (!choix.verifie) {
        if (!context.mounted) return false;
        final quandMeme = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            title: Row(children: [
              const Icon(Icons.warning_amber_rounded, color: Colors.orange),
              const SizedBox(width: 8),
              Expanded(child: Text(_t('dossier-attention'))),
            ]),
            content: Text(_t('dossier-non-verifie')),
            actions: [
              TextButton(
                  onPressed: () => Navigator.of(c).pop(false),
                  child: Text(_t('dossier-retour'))),
              ElevatedButton(
                  onPressed: () => Navigator.of(c).pop(true),
                  child: Text(_t('dossier-continuer-non-verifie'))),
            ],
          ),
        );
        if (quandMeme != true) continue;
      }
      await _dssJournaliser(id, choix.dossier, choix.verifie);
      return true;
    }
    if (!context.mounted) return false;
    final sansDossier = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Row(children: [
          const Icon(Icons.warning_amber_rounded, color: Colors.orange),
          const SizedBox(width: 8),
          Expanded(child: Text(_t('dossier-attention'))),
        ]),
        content: Text(_t('dossier-sans')),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(c).pop(false),
              child: Text(_t('dossier-retour'))),
          ElevatedButton(
              onPressed: () => Navigator.of(c).pop(true),
              child: Text(_t('dossier-continuer-sans'))),
        ],
      ),
    );
    if (sansDossier != true) continue;
    if (!context.mounted) return true;
    final nom = await showDialog<String>(
      context: context,
      builder: (_) => const _DssRangerPrive(),
    );
    // Sans dossier = usage privé : le PC va toujours dans « Privé ».
    await dssAjouterPrive(id, nom: nom ?? '');
    return true;
  }
}

class _DssSaisieDossier extends StatefulWidget {
  final String id;
  const _DssSaisieDossier({required this.id});

  @override
  State<_DssSaisieDossier> createState() => _DssSaisieDossierState();
}

class _DssSaisieDossierState extends State<_DssSaisieDossier> {
  final TextEditingController _champ = TextEditingController();
  String? _erreur;
  bool _enCours = false;

  Future<void> _valider() async {
    if (_enCours) return;
    final v = _champ.text.trim().toUpperCase();
    if (v.isEmpty) {
      Navigator.of(context).pop(const _DssChoix('', false));
      return;
    }
    if (!_dssFormatDossier.hasMatch(v)) {
      setState(() => _erreur = _t('dossier-format'));
      return;
    }
    setState(() {
      _enCours = true;
      _erreur = null;
    });
    final existe = await _dssVerifierDossier(v);
    if (!mounted) return;
    if (existe == false) {
      setState(() {
        _enCours = false;
        _erreur = _t('dossier-inconnu');
      });
      return;
    }
    Navigator.of(context).pop(_DssChoix(v, existe == true));
  }

  @override
  void dispose() {
    _champ.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('${_t('dossier-titre')} ${formatID(widget.id)}'),
      content: SizedBox(
        width: 360,
        child: TextField(
          controller: _champ,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[dD0-9-]')),
            LengthLimitingTextInputFormatter(14),
          ],
          decoration: InputDecoration(
            labelText: _t('dossier-champ'),
            hintText: 'D-20261219-001',
            errorText: _erreur,
          ),
          onSubmitted: (_) => _valider(),
        ),
      ),
      actions: [
        TextButton(
            onPressed: _enCours ? null : () => Navigator.of(context).pop(),
            child: Text(translate('Cancel'))),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
              backgroundColor: _kDssMarine, foregroundColor: Colors.white),
          onPressed: _enCours ? null : _valider,
          child: _enCours
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white))
              : Text(translate('Connect')),
        ),
      ],
    );
  }
}

class _DssRangerPrive extends StatefulWidget {
  const _DssRangerPrive();

  @override
  State<_DssRangerPrive> createState() => _DssRangerPriveState();
}

class _DssRangerPriveState extends State<_DssRangerPrive> {
  final TextEditingController _nom = TextEditingController();

  @override
  void dispose() {
    _nom.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_t('prive-ranger')),
      content: SizedBox(
        width: 360,
        child: TextField(
          controller: _nom,
          autofocus: true,
          decoration: InputDecoration(
            labelText: _t('prive-nom'),
            hintText: _t('prive-exemple'),
          ),
          onSubmitted: (v) => Navigator.of(context).pop(v),
        ),
      ),
      actions: [
        ElevatedButton(
          style: ElevatedButton.styleFrom(
              backgroundColor: _kDssMarine, foregroundColor: Colors.white),
          onPressed: () => Navigator.of(context).pop(_nom.text),
          child: Text(_t('prive-oui')),
        ),
      ],
    );
  }
}

/// Paramètres → Général (version technicien) : jeton « technicien » de DSS Gestion,
/// qui sert seulement à vérifier qu'un n° de dossier existe.
class DssJetonGestion extends StatefulWidget {
  const DssJetonGestion({Key? key}) : super(key: key);

  @override
  State<DssJetonGestion> createState() => _DssJetonGestionState();
}

class _DssJetonGestionState extends State<DssJetonGestion> {
  final TextEditingController _champ = TextEditingController();
  bool _enregistre = bind.mainGetLocalOption(key: _kDssJeton).isNotEmpty;

  @override
  void dispose() {
    _champ.dispose();
    super.dispose();
  }

  Future<void> _enregistrer(String valeur) async {
    await bind.mainSetLocalOption(key: _kDssJeton, value: valeur.trim());
    _champ.clear();
    setState(() => _enregistre = valeur.trim().isNotEmpty);
    if (valeur.trim().isEmpty) {
      await bind.mainSetLocalOption(key: _kDssEtatPoste, value: '');
    } else {
      await dssEnregistrerPoste();
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_t(_enregistre ? 'jeton-present' : 'jeton-absent')),
          if (_enregistre && dssEtatPoste().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(_t('poste-${dssEtatPoste()}'),
                style: TextStyle(
                    fontSize: 12,
                    color: dssEtatPoste() == 'actif' ? null : Colors.orange)),
          ],
          const SizedBox(height: 4),
          Text(
            dssJournalEnAttente() == 0
                ? _t('journal-a-jour')
                : _t('journal-attente')
                    .replaceAll('{n}', '${dssJournalEnAttente()}'),
            style: const TextStyle(fontSize: 12),
          ),
          if (dssJournalRefuses() > 0)
            Text(
                _t('journal-refuses')
                    .replaceAll('{n}', '${dssJournalRefuses()}'),
                style: const TextStyle(fontSize: 12, color: Colors.orange)),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _champ,
                obscureText: true,
                decoration: InputDecoration(
                  isDense: true,
                  labelText: _t('jeton-champ'),
                  hintText: 'dsst_...',
                ),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: () {
                if (_champ.text.trim().startsWith('dsst_')) {
                  _enregistrer(_champ.text);
                } else {
                  showToast(_t('jeton-format'));
                }
              },
              child: Text(translate('Save')),
            ),
            if (_enregistre) ...[
              const SizedBox(width: 8),
              TextButton(
                onPressed: () => _enregistrer(''),
                child: Text(translate('Delete')),
              ),
            ],
          ]),
        ],
      ),
    );
  }
}
