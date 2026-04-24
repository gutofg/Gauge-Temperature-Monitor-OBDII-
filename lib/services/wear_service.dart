import 'dart:convert';
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_wear_os_connectivity/flutter_wear_os_connectivity.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'obd_service.dart';

class WearService {
  final FlutterWearOsConnectivity _wearOsConnectivity = FlutterWearOsConnectivity();
  final ObdService _obdService;
  StreamSubscription? _pingSub;
  
  WearService(this._obdService) {
    _init();
  }
  
  Future<void> _init() async {
    try {
      await _wearOsConnectivity.configureWearableAPI();
      
      _obdService.temperature.addListener(_onTemperatureChanged);
      _obdService.isEcuConnected.addListener(_onEcuConnectionChanged);
      _pingSub = _obdService.dataPingStream.stream.listen((_) => _onDataPing());
      debugPrint('WearService inicializado e ouvindo temperaturas e conexões ECU.');
      
      // Sincroniza configurações atuais logo no início, caso existam relógios pareados
      final prefs = await SharedPreferences.getInstance();
      int alertTemp = prefs.getInt('watch_alertTemp') ?? 100;
      bool vibrate = prefs.getBool('watch_vibrate') ?? true;
      int vibrateDelay = prefs.getInt('watch_vibrateDelay') ?? 5;
      bool useAod = prefs.getBool('watch_useAod') ?? true;
      syncSettings(alertTemp: alertTemp, vibrate: vibrate, vibrateDelay: vibrateDelay, useAod: useAod);
      
    } catch (e) {
      debugPrint('Erro ao inicializar WearService: $e');
    }
  }

  void _onEcuConnectionChanged() async {
    if (_obdService.isEcuConnected.value) {
      final prefs = await SharedPreferences.getInstance();
      bool autoOpen = prefs.getBool('watch_autoOpenApp') ?? false;
      
      if (autoOpen) {
        try {
          final devices = await _wearOsConnectivity.getConnectedDevices();
          for (var device in devices) {
              _wearOsConnectivity.sendMessage(
                utf8.encode('launch'),
                deviceId: device.id,
                path: '/launch_app',
              );
          }
        } catch (e) {
          debugPrint('Erro ao enviar sinal de launch: $e');
        }
      }
    }
  }
  
  void _onDataPing() async {
    final temp = _obdService.temperature.value;
    if (temp != null) {
      final dataBytes = utf8.encode(temp.toString());
      try {
        final devices = await _wearOsConnectivity.getConnectedDevices();
        for (var device in devices) {
            _wearOsConnectivity.sendMessage(
              dataBytes,
              deviceId: device.id,
              path: '/temp_update',
            );
        }
      } catch (e) {
        debugPrint('Erro ao enviar mensagem de ping: $e');
      }
    }
  }

  void _onTemperatureChanged() async {
    final temp = _obdService.temperature.value;
    if (temp != null) {
      // Sincroniza via DataClient para garantir que o relógio receba mesmo em background
      _wearOsConnectivity.syncData(
        path: '/temp_update',
        data: {'temp': temp},
        isUrgent: true,
      );
    }
  }

  void syncSettings({required int alertTemp, required bool vibrate, required int vibrateDelay, required bool useAod}) async {
    final payload = {
      'alertTemp': alertTemp,
      'vibrate': vibrate,
      'vibrateDelay': vibrateDelay,
      'useAod': useAod,
    };
    
    try {
      final devices = await _wearOsConnectivity.getConnectedDevices();
      final dataBytes = utf8.encode(jsonEncode(payload));
      for (var device in devices) {
          _wearOsConnectivity.sendMessage(
            dataBytes,
            deviceId: device.id,
            path: '/watch_settings_msg',
          );
      }
    } catch (e) {
      debugPrint('Erro ao enviar settings imediatos: $e');
    }

    _wearOsConnectivity.syncData(
      path: '/watch_settings',
      data: payload,
      isUrgent: true,
    );
  }
  
  void dispose() {
    _obdService.temperature.removeListener(_onTemperatureChanged);
    _obdService.isEcuConnected.removeListener(_onEcuConnectionChanged);
    _pingSub?.cancel();
  }
}

