// DSS, version technicien : n° de dossier demandé à chaque connexion sortante,
// et rubrique « Privé » pour les PC de la famille (connexions sans dossier).
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/formatter/id_formatter.dart';
import 'package:flutter_hbb/models/platform_model.dart';

const Color _kDssMarine = Color(0xFF000457);
const String _kDssPrives = 'dss-prives';
const String _kDssJournal = 'dss-journal';
const String _kDssDossierPair = 'dss-dossier';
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
Future<void> _dssJournaliser(String id, String dossier) async {
  List<dynamic> journal = [];
  try {
    final v = bind.mainGetLocalOption(key: _kDssJournal);
    if (v.isNotEmpty) journal = jsonDecode(v) as List;
  } catch (_) {}
  journal.add({
    'date': DateTime.now().toUtc().toIso8601String(),
    'id': id,
    'dossier': dossier,
  });
  await bind.mainSetLocalOption(key: _kDssJournal, value: jsonEncode(journal));
}

/// Vrai si la connexion peut partir. Les PC de la rubrique « Privé » passent
/// sans question.
Future<bool> dssDemanderDossier(BuildContext context, String id) async {
  if (dssEstPrive(id)) return true;
  final precedent = await bind.mainGetPeerOption(id: id, key: _kDssDossierPair);
  while (true) {
    if (!context.mounted) return false;
    final dossier = await showDialog<String>(
      context: context,
      builder: (_) => _DssSaisieDossier(id: id, initial: precedent),
    );
    if (dossier == null) return false;
    if (dossier.isNotEmpty) {
      await bind.mainSetPeerOption(
          id: id, key: _kDssDossierPair, value: dossier);
      await _dssJournaliser(id, dossier);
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
    if (nom != null) await dssAjouterPrive(id, nom: nom);
    return true;
  }
}

class _DssSaisieDossier extends StatefulWidget {
  final String id;
  final String initial;
  const _DssSaisieDossier({required this.id, required this.initial});

  @override
  State<_DssSaisieDossier> createState() => _DssSaisieDossierState();
}

class _DssSaisieDossierState extends State<_DssSaisieDossier> {
  late final TextEditingController _champ =
      TextEditingController(text: widget.initial);
  String? _erreur;

  void _valider() {
    final v = _champ.text.trim().toUpperCase();
    if (v.isEmpty) {
      Navigator.of(context).pop('');
    } else if (_dssFormatDossier.hasMatch(v)) {
      Navigator.of(context).pop(v);
    } else {
      setState(() => _erreur = _t('dossier-format'));
    }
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
            onPressed: () => Navigator.of(context).pop(),
            child: Text(translate('Cancel'))),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
              backgroundColor: _kDssMarine, foregroundColor: Colors.white),
          onPressed: _valider,
          child: Text(translate('Connect')),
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
        TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(_t('prive-ne-pas-ranger'))),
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
