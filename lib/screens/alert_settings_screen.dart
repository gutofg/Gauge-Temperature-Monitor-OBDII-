import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AlertSettingsScreen extends StatefulWidget {
  final VoidCallback onSettingsChanged;
  const AlertSettingsScreen({Key? key, required this.onSettingsChanged}) : super(key: key);

  @override
  State<AlertSettingsScreen> createState() => _AlertSettingsScreenState();
}

class _AlertSettingsScreenState extends State<AlertSettingsScreen> {
  int _maxTemp = 100;
  bool _visualAlert = true;
  bool _soundAlert = true;
  int _soundRepeatDelay = 5; // seconds
  String _soundType = 'blip.wav';
  double _alertVolume = 1.0;
  int _duckDelay = 400; // ms

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _maxTemp = prefs.getInt('alert_maxTemp') ?? 100;
      _visualAlert = prefs.getBool('alert_visual') ?? true;
      _soundAlert = prefs.getBool('alert_sound') ?? true;
      _soundRepeatDelay = prefs.getInt('alert_soundDelay') ?? 5;
      _soundType = prefs.getString('alert_soundType') ?? 'blip.wav';
      _alertVolume = prefs.getDouble('alert_volume') ?? 1.0;
      _duckDelay = prefs.getInt('alert_duckDelay') ?? 400;
    });
  }

  Future<void> _saveSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('alert_maxTemp', _maxTemp);
    await prefs.setBool('alert_visual', _visualAlert);
    await prefs.setBool('alert_sound', _soundAlert);
    await prefs.setInt('alert_soundDelay', _soundRepeatDelay);
    await prefs.setString('alert_soundType', _soundType);
    await prefs.setDouble('alert_volume', _alertVolume);
    await prefs.setInt('alert_duckDelay', _duckDelay);
    widget.onSettingsChanged();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Configurações de Alerta'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          const Text(
            'Defina os limites de segurança para a temperatura do motor. Caso a leitura ultrapasse o limite, avisos sonoros e visuais serão disparados.',
            style: TextStyle(color: Colors.grey, fontSize: 14),
          ),
          const SizedBox(height: 24),
          
          ListTile(
            title: const Text('Limite de Temperatura (°C)', style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text('Disparar quando atingir: $_maxTemp°C', style: const TextStyle(color: Colors.redAccent)),
          ),
          Slider(
            value: _maxTemp.toDouble(),
            min: 80,
            max: 140,
            divisions: 60,
            label: '$_maxTemp°C',
            activeColor: Colors.redAccent,
            onChanged: (val) {
              setState(() => _maxTemp = val.toInt());
              _saveSettings();
            },
          ),
          const Divider(),
          
          SwitchListTile(
            title: const Text('Alerta Visual', style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: const Text('Faz a tela e a janela flutuante piscarem em vermelho quando entrar em estado crítico.'),
            value: _visualAlert,
            activeColor: Colors.redAccent,
            onChanged: (val) {
              setState(() => _visualAlert = val);
              _saveSettings();
            },
          ),
          const Divider(),
          
          SwitchListTile(
            title: const Text('Alarme Sonoro (Canal de Mídia)', style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: const Text('Toca um bipe automotivo contínuo pela saída de rádio do carro/media.'),
            value: _soundAlert,
            onChanged: (val) {
              setState(() => _soundAlert = val);
              _saveSettings();
            },
          ),
          if (_soundAlert) ...[
            ListTile(
              title: const Text('Tipo de Som', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('Escolha a textura sonora do alarme.'),
              trailing: DropdownButton<String>(
                value: _soundType,
                items: const [
                  DropdownMenuItem(value: 'blip.wav', child: Text('Bipe Agudo')),
                  DropdownMenuItem(value: 'warble.wav', child: Text('Sirene Grave')),
                  DropdownMenuItem(value: 'triple_beep.wav', child: Text('Bipe Triplo')),
                ],
                onChanged: (val) {
                  setState(() => _soundType = val ?? 'blip.wav');
                  _saveSettings();
                },
              ),
            ),
            ListTile(
              title: const Text('Volume Mestre do Alerta', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('Proporção do volume em relação ao dispositivo (${(_alertVolume * 100).toInt()}%)'),
            ),
            Slider(
              value: _alertVolume,
              min: 0.1,
              max: 1.0,
              divisions: 9,
              label: '${(_alertVolume * 100).toInt()}%',
              activeColor: Colors.blueAccent,
              onChanged: (val) {
                setState(() => _alertVolume = val);
                _saveSettings();
              },
            ),
            ListTile(
              title: const Text('Tempo de Antecipação (Abaixar rádio antes do Bipe)', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('Espera $_duckDelay milissegundos após abaixar a música original pra disparar o bipe.'),
            ),
            Slider(
              value: _duckDelay.toDouble(),
              min: 0,
              max: 1500,
              divisions: 15,
              label: '$_duckDelay ms',
              activeColor: Colors.blueAccent,
              onChanged: (val) {
                setState(() => _duckDelay = val.toInt());
                _saveSettings();
              },
            ),
            ListTile(
              title: const Text('Intervalo da Notificação Sonora', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('De quanto em quanto tempo o som deve repetir? ($_soundRepeatDelay segundos)'),
            ),
            Slider(
              value: _soundRepeatDelay.toDouble(),
              min: 1,
              max: 60,
              divisions: 59,
              label: '$_soundRepeatDelay s',
              activeColor: Colors.blueAccent,
              onChanged: (val) {
                setState(() => _soundRepeatDelay = val.toInt());
                _saveSettings();
              },
            ),
          ],
        ],
      ),
    );
  }
}
