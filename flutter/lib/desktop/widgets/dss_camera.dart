// DSS : orientation de l'image de la caméra distante, réglable par celui qui regarde.
// Certaines webcams envoient une image à l'envers sous Windows : on la retourne à
// l'affichage, sans rien changer sur le PC distant. Le choix est gardé pour ce PC.
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../models/model.dart';
import '../../models/platform_model.dart';

const String _kDssCameraRetourner = 'dss-camera-retourner';
const String _kDssCameraMiroir = 'dss-camera-miroir';

class DssOrientationCamera {
  final RxBool retourner = false.obs; // haut / bas
  final RxBool miroir = false.obs; // gauche / droite

  static final Map<String, DssOrientationCamera> _parSession = {};

  static DssOrientationCamera de(FFI ffi) {
    final cle = ffi.sessionId.toString();
    final existant = _parSession[cle];
    if (existant != null) return existant;
    final o = DssOrientationCamera();
    _parSession[cle] = o;
    o._charger(ffi);
    return o;
  }

  static void oublier(FFI ffi) => _parSession.remove(ffi.sessionId.toString());

  Future<void> _charger(FFI ffi) async {
    final r = await bind.sessionGetFlutterOption(
        sessionId: ffi.sessionId, k: _kDssCameraRetourner);
    final m = await bind.sessionGetFlutterOption(
        sessionId: ffi.sessionId, k: _kDssCameraMiroir);
    retourner.value = r == 'Y';
    miroir.value = m == 'Y';
  }

  void changerRetourner(FFI ffi, bool v) {
    retourner.value = v;
    bind.sessionSetFlutterOption(
        sessionId: ffi.sessionId, k: _kDssCameraRetourner, v: v ? 'Y' : '');
  }

  void changerMiroir(FFI ffi, bool v) {
    miroir.value = v;
    bind.sessionSetFlutterOption(
        sessionId: ffi.sessionId, k: _kDssCameraMiroir, v: v ? 'Y' : '');
  }

  /// Applique l'orientation choisie à l'image affichée.
  Widget appliquer(Widget enfant) {
    final sx = miroir.value ? -1.0 : 1.0;
    final sy = retourner.value ? -1.0 : 1.0;
    if (sx == 1.0 && sy == 1.0) return enfant;
    return Transform(
      alignment: Alignment.center,
      transform: Matrix4.diagonal3Values(sx, sy, 1.0),
      child: enfant,
    );
  }
}
