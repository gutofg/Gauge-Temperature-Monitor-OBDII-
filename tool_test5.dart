import 'package:flutter_overlay_window/flutter_overlay_window.dart';
void demo() async {
  OverlayPosition p = await FlutterOverlayWindow.getOverlayPosition() as OverlayPosition;
  print(p.x);
  print(p.y);
  print(p.dx);
  print(p.dy);
}
