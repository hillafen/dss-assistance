// DSS : contrat de licence à lire en entier et à accepter au premier lancement
// (version client). Le bouton « J’accepte » ne s’active qu’une fois le texte
// défilé jusqu’en bas. Refuser ferme le programme.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:window_manager/window_manager.dart';

const Color _kDssMarine = Color(0xFF000457);
const String _kDssContratAccepte = 'dss-contrat-accepte';

/// Vrai pendant l’affichage du contrat : la page d’accueil ne doit pas
/// redimensionner la fenêtre pendant ce temps.
bool dssContratOuvert = false;

String _dssTexte(String cle) => translate('dss-texte:$cle');

/// Relecture depuis Paramètres → À propos, sans rien demander.
void dssAfficherContrat(BuildContext context) {
  showDialog<bool>(
    context: context,
    builder: (_) => const _DssContratDialogue(lecture: true),
  );
}

/// À appeler une fois la page d’accueil affichée.
/// Renvoie true si le contrat a été affiché (puis accepté).
Future<bool> dssVerifierContrat(BuildContext context) async {
  final version = bind.mainGetBuildinOption(key: 'dss-contrat-version');
  if (version.isEmpty || dssContratOuvert) return false;
  if (bind.mainGetLocalOption(key: _kDssContratAccepte) == version) {
    return false;
  }
  dssContratOuvert = true;

  final receptionSeule = bind.isIncomingOnly();
  if (receptionSeule) {
    // La fenêtre d’accueil est trop petite (280 × 300) pour lire le contrat.
    await windowManager.setSize(const Size(660, 640));
    await windowManager.center();
  }
  await windowManager.show();
  await windowManager.focus();
  if (!context.mounted) {
    dssContratOuvert = false;
    return false;
  }

  final accepte = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _DssContratDialogue(),
  );

  if (accepte == true) {
    await bind.mainSetLocalOption(key: _kDssContratAccepte, value: version);
    dssContratOuvert = false;
    if (receptionSeule) {
      await windowManager.setSize(getIncomingOnlyHomeSize());
      await windowManager.center();
    }
    return true;
  } else {
    SystemNavigator.pop();
    // https://github.com/flutter/flutter/issues/66631
    exit(0);
  }
}

class _DssContratDialogue extends StatefulWidget {
  final bool lecture;
  const _DssContratDialogue({this.lecture = false});

  @override
  State<_DssContratDialogue> createState() => _DssContratDialogueState();
}

class _DssContratDialogueState extends State<_DssContratDialogue> {
  final ScrollController _defilement = ScrollController();
  bool _luJusquauBout = false;

  @override
  void initState() {
    super.initState();
    _defilement.addListener(_verifierFin);
    // Si le texte tient entièrement dans la fenêtre, il n’y a rien à faire défiler.
    WidgetsBinding.instance.addPostFrameCallback((_) => _verifierFin());
  }

  void _verifierFin() {
    if (_luJusquauBout || !_defilement.hasClients) return;
    final p = _defilement.position;
    if (p.pixels >= p.maxScrollExtent - 4) {
      setState(() => _luJusquauBout = true);
    }
  }

  @override
  void dispose() {
    _defilement.removeListener(_verifierFin);
    _defilement.dispose();
    super.dispose();
  }

  List<Widget> _paragraphes(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium;
    final titre = RegExp(r'^\d+\. ');
    final blocs = _dssTexte('contrat').trim().split(RegExp(r'\n\s*\n'));
    return blocs.map((bloc) {
      final lignes = bloc
          .split('\n')
          .map((l) => l.startsWith('- ') ? '•  ${l.substring(2)}' : l)
          .toList();
      final aUnTitre = lignes.length > 1 && titre.hasMatch(lignes.first);
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text.rich(
          TextSpan(style: style, children: [
            if (aUnTitre)
              TextSpan(
                text: '${lignes.first}\n',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            TextSpan(text: (aUnTitre ? lignes.skip(1) : lignes).join('\n')),
          ]),
        ),
      );
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: widget.lecture,
      child: AlertDialog(
        titlePadding: EdgeInsets.zero,
        title: Container(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
          decoration: const BoxDecoration(
            color: _kDssMarine,
            borderRadius: BorderRadius.vertical(top: Radius.circular(4)),
          ),
          child: Text(
            _dssTexte('contrat-titre'),
            style: const TextStyle(
                color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ),
        content: SizedBox(
          width: 560,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 360),
                  child: Scrollbar(
                    controller: _defilement,
                    thumbVisibility: true,
                    child: SingleChildScrollView(
                      controller: _defilement,
                      padding: const EdgeInsets.only(right: 14),
                      child: SelectionArea(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: _paragraphes(context),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (!_luJusquauBout && !widget.lecture)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Row(children: [
                    const Icon(Icons.arrow_downward, size: 16),
                    const SizedBox(width: 6),
                    Expanded(
                        child: Text(_dssTexte('contrat-consigne'),
                            style: const TextStyle(fontSize: 12))),
                  ]),
                ),
            ],
          ),
        ),
        actions: widget.lecture
            ? [
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kDssMarine,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(_dssTexte('contrat-fermer')),
                ),
              ]
            : [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: Text(_dssTexte('contrat-refuser')),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kDssMarine,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: _luJusquauBout
                      ? () => Navigator.of(context).pop(true)
                      : null,
                  child: Text(_dssTexte('contrat-accepter')),
                ),
              ],
      ),
    );
  }
}
