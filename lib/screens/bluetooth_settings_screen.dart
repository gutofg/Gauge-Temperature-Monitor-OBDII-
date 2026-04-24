import 'package:flutter/material.dart';
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/obd_service.dart';

class BluetoothSettingsScreen extends StatefulWidget {
  const BluetoothSettingsScreen({Key? key}) : super(key: key);

  @override
  State<BluetoothSettingsScreen> createState() => _BluetoothSettingsScreenState();
}

class _BluetoothSettingsScreenState extends State<BluetoothSettingsScreen> {
  final ObdService _obdService = ObdService();
  List<BluetoothDevice> _devicesList = [];
  String? _defaultDeviceId;
  bool _autoConnect = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadSettingsAndDevices();
  }

  Future<void> _loadSettingsAndDevices() async {
    final prefs = await SharedPreferences.getInstance();
    
    try {
      List<BluetoothDevice> devices = await _obdService.getPairedDevices();
      setState(() {
        _devicesList = devices;
        _defaultDeviceId = prefs.getString('defaultDeviceId');
        _autoConnect = prefs.getBool('autoConnectBluetooth') ?? false;
        
        // Verifica se o id padrao salvo ainda existe na lista pareada
        if (_defaultDeviceId != null && !_devicesList.any((d) => d.address == _defaultDeviceId)) {
          _defaultDeviceId = null;
        }
        
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _saveAutoConnect(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('autoConnectBluetooth', value);
    setState(() {
      _autoConnect = value;
    });
  }

  Future<void> _saveDefaultDevice(String? deviceId) async {
    final prefs = await SharedPreferences.getInstance();
    if (deviceId == null) {
      await prefs.remove('defaultDeviceId');
    } else {
      await prefs.setString('defaultDeviceId', deviceId);
    }
    setState(() {
      _defaultDeviceId = deviceId;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Configurações de Bluetooth'),
      ),
      body: _isLoading 
        ? const Center(child: CircularProgressIndicator())
        : ListView(
            padding: const EdgeInsets.all(16.0),
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Auto-conectar ao iniciar', style: TextStyle(fontWeight: FontWeight.bold)),
                subtitle: const Text('Sempre tentar conectar ao dispositivo padrão assim que o aplicativo abrir.'),
                value: _autoConnect,
                onChanged: _saveAutoConnect,
              ),
              const Divider(height: 32),
              const Text('Dispositivo OBD2 Padrão', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const Text('Selecione abaixo o dispositivo para conexão padrão ou deixe desmarcado.', style: TextStyle(fontSize: 13, color: Colors.grey)),
              const SizedBox(height: 16),
              if (_devicesList.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16.0),
                  child: Text('Nenhum dispositivo Bluetooth pareado encontrado.', textAlign: TextAlign.center, style: TextStyle(color: Colors.orange)),
                )
              else ...[
                RadioListTile<String?>(
                  title: const Text('Nenhum (Escolher manualmente)'),
                  value: null,
                  groupValue: _defaultDeviceId,
                  onChanged: _saveDefaultDevice,
                ),
                ..._devicesList.map((device) {
                  return RadioListTile<String?>(
                    title: Text(device.name ?? device.address),
                    subtitle: Text(device.address),
                    value: device.address,
                    groupValue: _defaultDeviceId,
                    onChanged: _saveDefaultDevice,
                  );
                }).toList(),
              ],
            ],
          ),
    );
  }
}
