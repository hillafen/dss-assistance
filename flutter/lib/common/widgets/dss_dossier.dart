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

/// Journal « date, ID, dossier » en attente d'envoi à serveur01 (réseau local).
Future<void> _dssJournaliser(String id, String dossier, bool verifie) async {
  List<dynamic> journal = [];
  try {
    final v = bind.mainGetLocalOption(key: _kDssJournal);
    if (v.isNotEmpty) journal = jsonDecode(v) as List;
  } catch (_) {}
  journal.add({
    'date': DateTime.now().toUtc().toIso8601String(),
    'id': id,
    'dossier': dossier,
    'verifie': verifie,
  });
  await bind.mainSetLocalOption(key: _kDssJournal, value: jsonEncode(journal));
  unawaited(dssEnvoyerJournal());
}

List<dynamic> _dssLireJournal() {
  try {
    final v = bind.mainGetLocalOption(key: _kDssJournal);
    if (v.isNotEmpty) return jsonDecode(v) as List;
  } catch (_) {}
  return [];
}

int dssJournalEnAttente() => _dssLireJournal().length;

bool _dssEnvoiEnCours = false;
Timer? _dssEnvoiMinuteur;

/// Envoi du journal à serveur01 par SSH, avec la clé dédiée ~/.ssh/dss-journal
/// (compte « dssjournal », qui ne peut que déposer le journal). Sans clé, ou hors
/// du réseau local, rien ne part et le journal attend le prochain essai.
Future<void> dssEnvoyerJournal() async {
  if (!dssEstTechnicien() || _dssEnvoiEnCours) return;
  if (!(Platform.isLinux || Platform.isWindows || Platform.isMacOS)) return;
  final lot = _dssLireJournal();
  if (lot.isEmpty) return;
  final maison =
      Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'] ?? '';
  final sep = Platform.pathSeparator;
  final cle = '$maison$sep.ssh${sep}dss-journal';
  if (maison.isEmpty || !File(cle).existsSync()) return;
  var hote = bind.mainGetLocalOption(key: 'dss-journal-serveur').trim();
  if (hote.isEmpty) hote = 'serveur01';
  if (!RegExp(r'^[A-Za-z0-9.-]{1,64}$').hasMatch(hote)) return;
  _dssEnvoiEnCours = true;
  try {
    final p = await Process.start('ssh', [
      '-i', cle,
      '-o', 'IdentitiesOnly=yes',
      '-o', 'BatchMode=yes',
      '-o', 'ConnectTimeout=5',
      '-o', 'StrictHostKeyChecking=accept-new',
      '-T',
      'dssjournal@$hote',
    ]);
    unawaited(p.stderr.drain<void>());
    final sortie = p.stdout.transform(utf8.decoder).join();
    p.stdin.add(utf8.encode(jsonEncode(lot)));
    await p.stdin.close();
    final code = await p.exitCode.timeout(const Duration(seconds: 30),
        onTimeout: () {
      p.kill();
      return -1;
    });
    final texte = await sortie.timeout(const Duration(seconds: 5),
        onTimeout: () => '');
    if (code != 0 || !texte.trim().startsWith('OK ')) return;
    // Retirer seulement ce qui vient d'être reçu : un appel noté pendant l'envoi reste.
    final envoyes = lot.map((e) => jsonEncode(e)).toSet();
    final reste =
        _dssLireJournal().where((e) => !envoyes.contains(jsonEncode(e))).toList();
    await bind.mainSetLocalOption(key: _kDssJournal, value: jsonEncode(reste));
  } catch (_) {
    // ssh absent ou serveur injoignable : nouvel essai plus tard.
  } finally {
    _dssEnvoiEnCours = false;
  }
}

/// Au démarrage de la version technicien, puis toutes les 15 minutes.
void dssDemarrerEnvoiJournal() {
  if (!dssEstTechnicien() || _dssEnvoiMinuteur != null) return;
  unawaited(dssEnvoyerJournal());
  _dssEnvoiMinuteur = Timer.periodic(
      const Duration(minutes: 15), (_) => unawaited(dssEnvoyerJournal()));
}

const String _kDssAdressePoste =
    'https://gestion.dss-informatique.com/api/assistance/technicien/poste';
const String _kDssEtatPoste = 'dss-etat-poste';
Timer? _dssPosteMinuteur;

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
Future<bool> dssDemanderDossier(BuildContext context, String id) async {
  if (dssEstPrive(id)) return true;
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
