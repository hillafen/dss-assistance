// DSS : à l’ouverture puis une fois par jour, recherche d’une nouvelle version de
// DSS-Assistance / DSS-Technicien (jamais de RustDesk officiel). La fiche de version
// est signée et vérifiée côté Rust (dss_maj.rs) ; ici on ne fait que proposer.
// Installé : « Installer maintenant / Plus tard ». Portable : « Télécharger » ouvre
// la page du site. Jamais pendant une session d’assistance.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/desktop/widgets/dss_contrat.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:url_launcher/url_launcher_string.dart';
import 'package:window_manager/window_manager.dart';

const Color _kDssMarine = Color(0xFF000457);

/// Vrai pendant l’affichage de la proposition de mise à jour : la page d’accueil
/// ne doit pas redimensionner la fenêtre pendant ce temps.
bool dssMajOuverte = false;
Timer? _dssMajRelance;

String _dssTexte(String cle) => translate('dss-texte:$cle');

/// Cherche une mise à jour et la propose s’il y en a une.
/// Renvoie true si la fenêtre (réception seule) a été agrandie puis rendue.
Future<bool> dssVerifierMaj(BuildContext context) async {
  if (dssMajOuverte || dssContratOuvert) return false;
  final Map<String, dynamic> m;
  try {
    m = jsonDecode(await bind.mainGetCommon(key: 'dss-maj-verifier'));
  } catch (_) {
    return false;
  }
  if (m['occupe'] == true) {
    // Session en cours : on réessaie dans 30 minutes.
    _dssMajRelance?.cancel();
    _dssMajRelance = Timer(const Duration(minutes: 30), () {
      if (context.mounted) dssVerifierMaj(context);
    });
    return false;
  }
  final version = m['version'];
  if (version is! String || !context.mounted || dssContratOuvert) return false;
  dssMajOuverte = true;

  final receptionSeule = bind.isIncomingOnly();
  if (receptionSeule) {
    await windowManager.setSize(const Size(560, 380));
    await windowManager.center();
  }
  await windowManager.show();
  await windowManager.focus();
  if (context.mounted) {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DssMajDialogue(
        version: version,
        actuelle: '${m['actuelle'] ?? ''}',
        page: '${m['page'] ?? ''}',
        // portable, technicien et Linux : annonce seule, ouverture de la page
        portable: m['mode'] == 'portable' ||
            m['mode'] == 'technicien' ||
            m['mode'] == 'linux',
        technicien: m['mode'] == 'technicien',
      ),
    );
  }
  dssMajOuverte = false;
  if (receptionSeule) {
    await windowManager.setSize(getIncomingOnlyHomeSize());
    await windowManager.center();
  }
  return receptionSeule;
}

void dssArreterMaj() {
  _dssMajRelance?.cancel();
  _dssMajRelance = null;
}

class _DssMajDialogue extends StatefulWidget {
  final String version;
  final String actuelle;
  final String page;
  final bool portable;
  final bool technicien;
  const _DssMajDialogue({
    required this.version,
    required this.actuelle,
    required this.page,
    required this.portable,
    required this.technicien,
  });

  @override
  State<_DssMajDialogue> createState() => _DssMajDialogueState();
}

/// Option locale posée juste avant une mise à jour : au démarrage suivant, la
/// fenêtre principale passe au premier plan (Windows la laisse sinon derrière).
const String kDssMajPremierPlan = 'dss-maj-premier-plan';

/// À appeler une fois la page d’accueil affichée.
Future<void> dssPremierPlanApresMaj() async {
  if (bind.mainGetLocalOption(key: kDssMajPremierPlan) != 'Y') return;
  await bind.mainSetLocalOption(key: kDssMajPremierPlan, value: '');
  await windowManager.show();
  await windowManager.restore();
  // Windows refuse de donner le focus à un programme lancé en arrière-plan :
  // passer un instant « toujours au-dessus » l’amène quand même devant.
  await windowManager.setAlwaysOnTop(true);
  await windowManager.focus();
  await Future.delayed(const Duration(milliseconds: 500));
  await windowManager.setAlwaysOnTop(false);
}

class _DssMajDialogueState extends State<_DssMajDialogue> {
  bool _enCours = false;
  String? _message;

  Future<void> _installer() async {
    setState(() => _enCours = true);
    // Le programme relancé par la mise à jour se mettra au premier plan.
    await bind.mainSetLocalOption(key: kDssMajPremierPlan, value: 'Y');
    final r = await bind.mainGetCommon(key: 'dss-maj-installer');
    if (!mounted) return;
    if (r == 'ok' || r == 'rien') {
      Navigator.of(context).pop();
      return;
    }
    await bind.mainSetLocalOption(key: kDssMajPremierPlan, value: '');
    setState(() {
      _enCours = false;
      _message = _dssTexte(r == 'occupe' ? 'maj-occupe' : 'maj-erreur');
    });
  }

  @override
  Widget build(BuildContext context) {
    final texte = _dssTexte('maj-texte')
        .replaceAll('{app}', bind.mainGetAppNameSync())
        .replaceAll('{version}', widget.version)
        .replaceAll('{actuelle}', widget.actuelle);
    final bouton = ElevatedButton.styleFrom(
      backgroundColor: _kDssMarine,
      foregroundColor: Colors.white,
    );
    return AlertDialog(
      titlePadding: EdgeInsets.zero,
      title: Container(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
        decoration: const BoxDecoration(
          color: _kDssMarine,
          borderRadius: BorderRadius.vertical(top: Radius.circular(4)),
        ),
        child: Text(
          _dssTexte('maj-titre'),
          style: const TextStyle(
              color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(texte),
            const SizedBox(height: 10),
            Text(
              _message ??
                  _dssTexte(_enCours
                      ? 'maj-en-cours'
                      : (widget.technicien
                          ? 'maj-technicien'
                          : widget.portable
                              ? 'maj-portable'
                              : 'maj-autorisation')),
              style: const TextStyle(fontSize: 12),
            ),
            if (_enCours)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: LinearProgressIndicator(),
              ),
          ],
        ),
      ),
      actions: _message != null
          ? [
              ElevatedButton(
                style: bouton,
                onPressed: () => Navigator.of(context).pop(),
                child: Text(_dssTexte('contrat-fermer')),
              ),
            ]
          : [
              TextButton(
                onPressed: _enCours ? null : () => Navigator.of(context).pop(),
                child: Text(_dssTexte('maj-plus-tard')),
              ),
              ElevatedButton(
                style: bouton,
                onPressed: _enCours
                    ? null
                    : widget.portable
                        ? () {
                            launchUrlString(widget.page);
                            Navigator.of(context).pop();
                          }
                        : _installer,
                child: Text(_dssTexte(
                    widget.portable ? 'maj-telecharger' : 'maj-installer')),
              ),
            ],
    );
  }
}
