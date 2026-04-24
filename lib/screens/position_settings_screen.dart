import 'package:flutter/material.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PositionSettingsScreen extends StatefulWidget {
  final bool isOverlayActive;
  const PositionSettingsScreen({Key? key, required this.isOverlayActive}) : super(key: key);

  @override
  State<PositionSettingsScreen> createState() => _PositionSettingsScreenState();
}

class _PositionSettingsScreenState extends State<PositionSettingsScreen> {
  String _overlayPosition = 'center';

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _overlayPosition = prefs.getString('overlayPosition') ?? 'center';
    });
  }

  Future<void> _saveSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('overlayPosition', _overlayPosition);
  }

  void _moveWindowFromApp(double dx, double dy) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    double currentX = prefs.getDouble('overlay_x') ?? 0;
    double currentY = prefs.getDouble('overlay_y') ?? 0;

    try {
      if (widget.isOverlayActive) {
         final pos = await FlutterOverlayWindow.getOverlayPosition();
         if (pos != null) {
            currentX = pos.x;
            currentY = pos.y;
         }
      }
    } catch (_) {}

    double newX = currentX + dx;
    double newY = currentY + dy;

    await prefs.setDouble('overlay_x', newX);
    await prefs.setDouble('overlay_y', newY);

    if (widget.isOverlayActive) {
       FlutterOverlayWindow.moveOverlay(OverlayPosition(newX, newY));
    }
  }

  Widget _buildControlArrow(IconData icon, double dx, double dy) {
    return GestureDetector(
      onTap: () => _moveWindowFromApp(dx, dy),
      child: Container(
        padding: const EdgeInsets.all(12),
        margin: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: Colors.blueAccent.withOpacity(0.2),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.blueAccent),
        ),
        child: Icon(icon, color: Colors.blueAccent, size: 32),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Ajuste de Posição'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          const Text('Posição de Início', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const Text('Escolha o local da tela de onde a janela sempre irá surgir.', style: TextStyle(fontSize: 13, color: Colors.grey)),
          const SizedBox(height: 8),
          DropdownButton<String>(
            isExpanded: true,
            value: _overlayPosition,
            onChanged: (val) async {
              if (val != null) {
                setState(() => _overlayPosition = val);
                await _saveSettings();
                final prefs = await SharedPreferences.getInstance();
                await prefs.remove('overlay_x');
                await prefs.remove('overlay_y');
              }
            },
            items: const [
              DropdownMenuItem(value: 'topLeft', child: Text('Cima Esquerda')),
              DropdownMenuItem(value: 'topCenter', child: Text('Cima Centro')),
              DropdownMenuItem(value: 'topRight', child: Text('Cima Direita')),
              DropdownMenuItem(value: 'centerLeft', child: Text('Centro Esquerda')),
              DropdownMenuItem(value: 'center', child: Text('Centro (Padrão)')),
              DropdownMenuItem(value: 'centerRight', child: Text('Centro Direita')),
              DropdownMenuItem(value: 'bottomLeft', child: Text('Baixo Esquerda')),
              DropdownMenuItem(value: 'bottomCenter', child: Text('Baixo Centro')),
              DropdownMenuItem(value: 'bottomRight', child: Text('Baixo Direita')),
            ],
          ),
          const SizedBox(height: 32),
          const Text('Ajuste Fino de Posição (Controle Remoto)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const Text('Use estas setas para mover a janela milimetricamente em tempo real.', style: TextStyle(fontSize: 13, color: Colors.grey)),
          const SizedBox(height: 12),
          if (!widget.isOverlayActive)
             Container(
               padding: const EdgeInsets.all(12),
               decoration: BoxDecoration(color: Colors.orange.withOpacity(0.2), borderRadius: BorderRadius.circular(8)),
               child: const Row(
                 children: [
                   Icon(Icons.warning, color: Colors.orange),
                   SizedBox(width: 8),
                   Expanded(child: Text('Ligue a Janela Flutuante para visualizar e usar as setas de calibração.', style: TextStyle(color: Colors.orange))),
                 ],
               ),
             )
          else
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildControlArrow(Icons.keyboard_arrow_up, 0, -35),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildControlArrow(Icons.keyboard_arrow_left, -35, 0),
                      // Placeholder invisível para formar um D-Pad perfeitamente quadrado
                      Opacity(opacity: 0, child: IgnorePointer(child: _buildControlArrow(Icons.circle, 0, 0))),
                      _buildControlArrow(Icons.keyboard_arrow_right, 35, 0),
                    ],
                  ),
                  _buildControlArrow(Icons.keyboard_arrow_down, 0, 35),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
