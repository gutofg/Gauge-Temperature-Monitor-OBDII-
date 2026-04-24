import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/wear_service.dart';

class WatchSettingsScreen extends StatefulWidget {
  final WearService? wearService;

  const WatchSettingsScreen({Key? key, this.wearService}) : super(key: key);

  @override
  State<WatchSettingsScreen> createState() => _WatchSettingsScreenState();
}

class _WatchSettingsScreenState extends State<WatchSettingsScreen> {
  bool _autoOpenApp = false;
  bool _backgroundWidgetOnly = false;
  bool _watchUseAod = true;
  int _watchAlertTemp = 100;
  bool _watchVibrate = true;
  int _watchVibrateDelay = 5;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _autoOpenApp = prefs.getBool('watch_autoOpenApp') ?? false;
      _backgroundWidgetOnly = prefs.getBool('watch_backgroundWidgetOnly') ?? false;
      _watchUseAod = prefs.getBool('watch_useAod') ?? true;
      _watchAlertTemp = prefs.getInt('watch_alertTemp') ?? 100;
      _watchVibrate = prefs.getBool('watch_vibrate') ?? true;
      _watchVibrateDelay = prefs.getInt('watch_vibrateDelay') ?? 5;
    });
  }

  Future<void> _saveSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('watch_autoOpenApp', _autoOpenApp);
    await prefs.setBool('watch_backgroundWidgetOnly', _backgroundWidgetOnly);
    await prefs.setBool('watch_useAod', _watchUseAod);
    await prefs.setInt('watch_alertTemp', _watchAlertTemp);
    await prefs.setBool('watch_vibrate', _watchVibrate);
    await prefs.setInt('watch_vibrateDelay', _watchVibrateDelay);

    // Enviar configs para o relógio
    widget.wearService?.syncSettings(
      alertTemp: _watchAlertTemp,
      vibrate: _watchVibrate,
      vibrateDelay: _watchVibrateDelay,
      useAod: _watchUseAod,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Configurações do Relógio'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          const Text(
            'Comportamento do Smartwatch',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.blueAccent),
          ),
          const SizedBox(height: 10),
          SwitchListTile(
            title: const Text('Abrir o App Automaticamente'),
            subtitle: const Text('Ao conectar na ECU, abre a tela do relógio sozinho.'),
            value: _autoOpenApp,
            onChanged: (val) {
              setState(() {
                _autoOpenApp = val;
                if (val) {
                  _backgroundWidgetOnly = false; // Não podem coexistir
                }
              });
              _saveSettings();
            },
          ),
          const Divider(),
          SwitchListTile(
            title: const Text('Manter Tela Sempre Ativa (AOD)'),
            subtitle: const Text('Impede que o app feche quando a tela apagar, mantendo-o em preto e branco atualizando ao vivo.'),
            value: _watchUseAod,
            onChanged: (val) {
              setState(() {
                _watchUseAod = val;
              });
              _saveSettings();
            },
          ),
          const Divider(),
          SwitchListTile(
            title: const Text('Rodar em Segundo Plano (Somente Widget)'),
            subtitle: const Text('Ao conectar na ECU, o relógio não abre o app, apenas atualiza o número no Widget (Complication).'),
            value: _backgroundWidgetOnly,
            onChanged: (val) {
              setState(() {
                _backgroundWidgetOnly = val;
                if (val) {
                  _autoOpenApp = false; // Não podem coexistir
                }
              });
              _saveSettings();
            },
          ),
          const SizedBox(height: 30),
          const Text(
            'Alertas no Relógio',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.redAccent),
          ),
          const SizedBox(height: 10),
          SwitchListTile(
            title: const Text('Vibrar o Relógio no Alerta'),
            subtitle: const Text('Faz o pulso vibrar quando a temperatura passa do limite.'),
            value: _watchVibrate,
            onChanged: (val) {
              setState(() {
                _watchVibrate = val;
              });
              _saveSettings();
            },
          ),
          if (_watchVibrate) ...[
            const Divider(),
            ListTile(
              title: const Text('Intervalo de Vibração (Repetição)'),
              subtitle: Text('Vibrar a cada: $_watchVibrateDelay segundos'),
            ),
            Slider(
              value: _watchVibrateDelay.toDouble(),
              min: 2,
              max: 30,
              divisions: 28,
              label: '$_watchVibrateDelay s',
              onChanged: (val) {
                setState(() {
                  _watchVibrateDelay = val.toInt();
                });
              },
              onChangeEnd: (val) {
                _saveSettings();
              },
            ),
          ],
          const Divider(),
          ListTile(
            title: const Text('Temperatura de Alerta no Relógio'),
            subtitle: Text('Atualmente: $_watchAlertTemp °C'),
          ),
          Slider(
            value: _watchAlertTemp.toDouble(),
            min: 80,
            max: 120,
            divisions: 40,
            label: '$_watchAlertTemp °C',
            onChanged: (val) {
              setState(() {
                _watchAlertTemp = val.toInt();
              });
            },
            onChangeEnd: (val) {
              _saveSettings();
            },
          ),
        ],
      ),
    );
  }
}
