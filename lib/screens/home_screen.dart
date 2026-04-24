import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:audioplayers/audioplayers.dart';
import '../services/obd_service.dart';
import 'position_settings_screen.dart';
import 'bluetooth_settings_screen.dart';
import 'overlay_widget.dart';
import 'alert_settings_screen.dart';
import '../services/wear_service.dart';
import 'watch_settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({Key? key}) : super(key: key);

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver, TickerProviderStateMixin {
  final ObdService _obdService = ObdService();
  WearService? _wearService;
  List<BluetoothDevice> _devicesList = [];
  BluetoothDevice? _selectedDevice;
  bool _isOverlayActive = false;
  
  int _currentIndex = 0;

  // Customization State
  double _bgOpacity = 0.6;
  Color _bgColor = Colors.black;
  Color _textColor = Colors.white;
  bool _showUnit = true;
  bool _showPing = true;
  double _fontSize = 28.0;
  
  // Lock mode
  bool _isLocked = false;
  bool _hideBackground = false; // Option to pretend it's a HUD
  
  bool _autoOverlay = false; // Auto open/close on bluetooth connect
  bool _startMinimized = false; // Send app to background on initialization
  bool _demoAutoStart = false; // Test auto-start flow with demo mode
  
  PingEffect _pingEffect = PingEffect.none;
  
  int _alertMaxTemp = 100;
  bool _alertVisual = true;
  bool _alertSound = true;
  int _alertSoundDelay = 5;
  String _alertSoundType = 'blip.wav';
  double _alertVolume = 1.0;
  int _duckDelay = 400;
  bool _isAlerting = false;
  Timer? _alertTimer;
  
  AnimationController? _alertColorCtrl;
  Animation<Color?>? _alertColorAnim;
  AudioPlayer? _audioPlayer;
  
  static const platform = MethodChannel('com.example.obdtemp/background');

  AnimationController? _pingController;
  Animation<Color?>? _pingAnimation;
  StreamSubscription? _pingSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    
    _wearService = WearService(_obdService);
    
    _audioPlayer = AudioPlayer();
    _audioPlayer!.setAudioContext(AudioContext(
      android: const AudioContextAndroid(
        isSpeakerphoneOn: true,
        stayAwake: false,
        contentType: AndroidContentType.music,
        usageType: AndroidUsageType.media,
        audioFocus: AndroidAudioFocus.gainTransientMayDuck, // Ducking out Spotify volume
      ),
      iOS: AudioContextIOS(
        category: AVAudioSessionCategory.playback,
        options: const {
          AVAudioSessionOptions.duckOthers,
          AVAudioSessionOptions.mixWithOthers,
        },
      ),
    ));
    _alertColorCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 500));
    _alertColorAnim = ColorTween(begin: Colors.red, end: Colors.transparent).animate(_alertColorCtrl!);
    
    _loadSettings();
    _requestPermissions().then((_) {
      _loadDevices();
    });

    _obdService.temperature.addListener(_onTemperatureChanged);
    _obdService.isConnected.addListener(_onConnectionChanged);
    
    _pingController = AnimationController(
       vsync: this,
       duration: const Duration(milliseconds: 600),
    );
    _pingAnimation = ColorTween(
       begin: Colors.white,
       end: Colors.transparent,
    ).animate(CurvedAnimation(
       parent: _pingController!,
       curve: Curves.easeOut,
    ));

    _pingSub = _obdService.dataPingStream.stream.listen((_) {
       if (mounted) {
         _pingController?.forward(from: 0.0);
       }
       if (_isOverlayActive && _showPing) {
         FlutterOverlayWindow.shareData(jsonEncode({'ping': DateTime.now().millisecondsSinceEpoch}));
       }
    });
    
    FlutterOverlayWindow.overlayListener.listen((event) async {
       if (event != null && event is String) {
          try {
             final data = jsonDecode(event);
             if (data is Map && data.containsKey('overlay_width')) {
                 final prefs = await SharedPreferences.getInstance();
                 await prefs.setInt('overlay_width', data['overlay_width'] as int);
                 await prefs.setInt('overlay_height', data['overlay_height'] as int);
             }
          } catch (_) {}
       }
    });
  }

  @override
  void dispose() {
    _wearService?.dispose();
    _alertTimer?.cancel();
    _audioPlayer?.dispose();
    _alertColorCtrl?.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _pingSub?.cancel();
    _pingController?.dispose();
    _obdService.temperature.removeListener(_onTemperatureChanged);
    _obdService.isConnected.removeListener(_onConnectionChanged);
    _obdService.disconnect();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.detached) {
      // O app foi encerrado/fechado definitivamente pelo usuário (swipe nos Recentes)
      FlutterOverlayWindow.closeOverlay();
    }
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _bgOpacity = prefs.getDouble('bgOpacity') ?? 0.6;
      _bgColor = Color(prefs.getInt('bgColor') ?? Colors.black.value);
      _textColor = Color(prefs.getInt('textColor') ?? Colors.white.value);
      _showUnit = prefs.getBool('showUnit') ?? true;
      _showPing = prefs.getBool('showPing') ?? true;
      _fontSize = prefs.getDouble('fontSize') ?? 28.0;
      _isLocked = prefs.getBool('isLocked') ?? false;
      _hideBackground = prefs.getBool('hideBackground') ?? false;
      _autoOverlay = prefs.getBool('autoOverlay') ?? false;
      _startMinimized = prefs.getBool('startMinimized') ?? false;
      _demoAutoStart = prefs.getBool('demoAutoStart') ?? false;
      _pingEffect = PingEffect.values[prefs.getInt('pingEffect') ?? 0];
      
      _alertMaxTemp = prefs.getInt('alert_maxTemp') ?? 100;
      _alertVisual = prefs.getBool('alert_visual') ?? true;
      _alertSound = prefs.getBool('alert_sound') ?? true;
      _alertSoundDelay = prefs.getInt('alert_soundDelay') ?? 5;
      _alertSoundType = prefs.getString('alert_soundType') ?? 'blip.wav';
      _alertVolume = prefs.getDouble('alert_volume') ?? 1.0;
      _duckDelay = prefs.getInt('alert_duckDelay') ?? 400;
    });
    _checkAlerts();
  }

  Future<void> _saveSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('bgOpacity', _bgOpacity);
    await prefs.setInt('bgColor', _bgColor.value);
    await prefs.setInt('textColor', _textColor.value);
    await prefs.setBool('showUnit', _showUnit);
    await prefs.setBool('showPing', _showPing);
    await prefs.setDouble('fontSize', _fontSize);
    await prefs.setBool('isLocked', _isLocked);
    await prefs.setBool('hideBackground', _hideBackground);
    await prefs.setBool('autoOverlay', _autoOverlay);
    await prefs.setBool('startMinimized', _startMinimized);
    await prefs.setBool('demoAutoStart', _demoAutoStart);
    await prefs.setInt('pingEffect', _pingEffect.index);
  }

  void _onConnectionChanged() {
    if (_autoOverlay) {
      if (_obdService.isConnected.value && !_isOverlayActive) {
        _openOverlay();
      } else if (!_obdService.isConnected.value && _isOverlayActive) {
        _closeOverlay();
      }
    }
  }

  Future<void> _requestPermissions() async {
    await [
      Permission.bluetooth,
      Permission.bluetoothConnect,
      Permission.bluetoothScan,
      Permission.location,
    ].request();
  }

  Future<void> _loadDevices() async {
    try {
      List<BluetoothDevice> devices = await _obdService.getPairedDevices();
      final prefs = await SharedPreferences.getInstance();
      String? defaultId = prefs.getString('defaultDeviceId');
      bool autoConnect = prefs.getBool('autoConnectBluetooth') ?? false;

      setState(() {
        _devicesList = devices;
        if (_devicesList.isNotEmpty) {
          if (defaultId != null && _devicesList.any((d) => d.address == defaultId)) {
             _selectedDevice = _devicesList.firstWhere((d) => d.address == defaultId);
             
             // Auto-connect procedure se configurado
             if (autoConnect && !_obdService.isConnected.value) {
                Future.delayed(const Duration(milliseconds: 500), () {
                   if (!_obdService.isConnected.value && mounted) {
                      if (_demoAutoStart) {
                         _obdService.startDemoMode();
                      } else if (!_obdService.isDemo) {
                         _obdService.connect(_selectedDevice!);
                      }
                   }
                });
             }
          } else {
             _selectedDevice = _devicesList.first;
          }
          
          if (_startMinimized) {
             Future.delayed(const Duration(milliseconds: 800), () {
                try {
                   platform.invokeMethod('moveToBackground');
                } catch (_) {}
             });
          }
        }
      });
    } catch (e) {
      debugPrint("Error loading devices: $e");
    }
  }

  void _broadcastState() {
    if (_isOverlayActive) {
      final data = {
        'temp': _obdService.temperature.value?.toString() ?? '--',
        'opacity': _bgOpacity,
        'color': _textColor.value,
        'bgColor': _bgColor.value,
        'showUnit': _showUnit,
        'showPing': _showPing,
        'fontSize': _fontSize,
        'isHudMode': _hideBackground,
        'isLocked': _isLocked,
        'pingEffect': _pingEffect.toString(),
        'isAlerting': _isAlerting && _alertVisual,
      };
      FlutterOverlayWindow.shareData(jsonEncode(data));
    }
  }

  void _onTemperatureChanged() {
    _checkAlerts();
    _broadcastState();
  }
  
  void _playAlertWithDuckingPreDelay() async {
     try {
        _audioPlayer?.setVolume(1.0); // Força um volume virtual máximo p/ o Android acionar Ducking
        await _audioPlayer?.play(AssetSource('sounds/silence.wav'));
        await Future.delayed(Duration(milliseconds: _duckDelay));
        
        _audioPlayer?.setVolume(_alertVolume);
        await _audioPlayer?.play(AssetSource('sounds/$_alertSoundType'));
     } catch (_) {}
  }
  
  void _checkAlerts({bool forceRefreshTimer = false}) {
    int currentTemp = _obdService.temperature.value ?? 0;
    bool shouldAlert = currentTemp >= _alertMaxTemp;
    
    if (shouldAlert != _isAlerting || (shouldAlert && forceRefreshTimer)) {
      _isAlerting = shouldAlert;
      setState(() {});
      if (_isAlerting) {
        if (_alertVisual) {
          if (!_alertColorCtrl!.isAnimating) _alertColorCtrl?.repeat(reverse: true);
        } else {
          _alertColorCtrl?.stop();
          _alertColorCtrl?.reset();
        }
        
        _alertTimer?.cancel();
        if (_alertSound) {
          _playAlertWithDuckingPreDelay();
          _alertTimer = Timer.periodic(Duration(seconds: _alertSoundDelay), (_) {
             if (_alertSound) {
                _playAlertWithDuckingPreDelay();
             }
          });
        }
      } else {
        _alertColorCtrl?.stop();
        _alertColorCtrl?.reset();
        _alertTimer?.cancel();
        _alertTimer = null;
      }
    } else if (_isAlerting) {
       // Apenas lida com o desligamento caso tenha alterado na metade do caminho sem forceRefresh
       if (!_alertVisual) {
          _alertColorCtrl?.stop();
          _alertColorCtrl?.reset();
       }
       if (!_alertSound) {
          _alertTimer?.cancel();
          _alertTimer = null;
       }
    }
  }
  
  void _openOverlay() async {
    bool hasPermission = await FlutterOverlayWindow.isPermissionGranted();
    if (!hasPermission) {
      bool? requested = await FlutterOverlayWindow.requestPermission();
      if (requested != true) return;
    }
    
    // Força feitura de serviço fantasma preso no Android se ele achar que já está ativo
    try {
      if (await FlutterOverlayWindow.isActive()) {
        await FlutterOverlayWindow.closeOverlay();
      }
    } catch (_) {}
    
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    int savedWidth = prefs.getInt('overlay_width') ?? 200;
    int savedHeight = prefs.getInt('overlay_height') ?? 100;
    
    String overlayPositionValue = prefs.getString('overlayPosition') ?? 'center';
    OverlayAlignment startingAlignment;
    switch (overlayPositionValue) {
      case 'topLeft': startingAlignment = OverlayAlignment.topLeft; break;
      case 'topCenter': startingAlignment = OverlayAlignment.topCenter; break;
      case 'topRight': startingAlignment = OverlayAlignment.topRight; break;
      case 'centerLeft': startingAlignment = OverlayAlignment.centerLeft; break;
      case 'centerRight': startingAlignment = OverlayAlignment.centerRight; break;
      case 'bottomLeft': startingAlignment = OverlayAlignment.bottomLeft; break;
      case 'bottomCenter': startingAlignment = OverlayAlignment.bottomCenter; break;
      case 'bottomRight': startingAlignment = OverlayAlignment.bottomRight; break;
      case 'center':
      default: startingAlignment = OverlayAlignment.center; break;
    }

    await FlutterOverlayWindow.showOverlay(
      enableDrag: !_isLocked, 
      overlayTitle: "Temperature Monitor",
      overlayContent: "Showing Coolant Temperature",
      flag: _isLocked ? OverlayFlag.clickThrough : OverlayFlag.defaultFlag,
      alignment: startingAlignment,
      visibility: NotificationVisibility.visibilityPublic,
      positionGravity: PositionGravity.none,
      height: savedHeight,
      width: savedWidth,
    );
    
    // Aplicar correção de Posicionamento diretamente pelo Main Process!
    if (prefs.containsKey('overlay_x') && prefs.containsKey('overlay_y')) {
       double savedX = prefs.getDouble('overlay_x')!;
       double savedY = prefs.getDouble('overlay_y')!;
       FlutterOverlayWindow.moveOverlay(OverlayPosition(savedX, savedY));
    }
    
    setState(() {
      _isOverlayActive = true;
    });
    
    Future.delayed(const Duration(milliseconds: 500), _broadcastState);
  }

  void _closeOverlay() async {
     await FlutterOverlayWindow.closeOverlay();
     setState(() {
        _isOverlayActive = false;
     });
  }

  void _toggleLock(bool lock) async {
     setState(() {
       _isLocked = lock;
     });
     _saveSettings();
     _broadcastState();
  }

  Widget _buildDashboard() {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        children: [
          DropdownButton<BluetoothDevice>(
            isExpanded: true,
            value: _selectedDevice,
            hint: const Text('Selecione um Aparelho OBD2 Pareado'),
            onChanged: (device) {
              setState(() {
                _selectedDevice = device;
              });
            },
            items: _devicesList.map((device) {
              return DropdownMenuItem(
                value: device,
                child: Text(device.name ?? device.address),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          AnimatedBuilder(
            animation: Listenable.merge([_obdService.isConnected, _obdService.isEcuConnected, _obdService.connectionStatus]),
            builder: (context, child) {
              bool isConnected = _obdService.isConnected.value;
              bool isEcuConnected = _obdService.isEcuConnected.value;
              bool isDemoActive = _obdService.isDemo;
              String statusRaw = _obdService.connectionStatus.value;
              bool isConnecting = statusRaw.contains('Tentando conectar');
              
              return Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
                    decoration: BoxDecoration(
                       color: Colors.grey.withOpacity(0.1),
                       borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                         Icon(Icons.bluetooth, size: 16, color: isConnected ? Colors.greenAccent : Colors.grey),
                         const SizedBox(width: 4),
                         Text('BT: ${isConnected ? "Conectado" : "Desconectado"}', 
                              style: TextStyle(color: isConnected ? Colors.greenAccent : Colors.grey, fontWeight: FontWeight.bold)),
                         const SizedBox(width: 16),
                         Icon(Icons.settings_input_component, size: 16, color: isEcuConnected ? Colors.greenAccent : (isConnected ? Colors.orangeAccent : Colors.grey)),
                         const SizedBox(width: 4),
                         Text('ECU: ${isEcuConnected ? "Conectada" : "Desconectada"}',
                              style: TextStyle(color: isEcuConnected ? Colors.greenAccent : (isConnected ? Colors.orangeAccent : Colors.grey), fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (statusRaw.isNotEmpty && statusRaw != 'Conectado com sucesso!' && statusRaw != 'Desconectado' && statusRaw != 'Conexão Cancelada')
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12.0),
                      child: Text(
                        statusRaw,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: statusRaw.contains('Falha') ? Colors.redAccent : Colors.orangeAccent,
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ElevatedButton.icon(
                    onPressed: _selectedDevice == null || isDemoActive
                        ? null
                        : () {
                            if (isConnected || isConnecting) {
                              _obdService.disconnect();
                            } else {
                              _obdService.connect(_selectedDevice!);
                            }
                          },
                    icon: Icon((isConnected || isConnecting) && !isDemoActive ? Icons.bluetooth_disabled : Icons.bluetooth),
                    label: Text((isConnected || isConnecting) && !isDemoActive ? (isConnected ? 'Desconectar' : 'Cancelar Conexão') : 'Conectar ao OBD2'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: (isConnected || isConnecting) && !isDemoActive ? Colors.red : Colors.green,
                      minimumSize: const Size.fromHeight(45),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: () {
                       if (isConnected && isDemoActive) {
                         _obdService.disconnect();
                       } else {
                         _obdService.startDemoMode();
                       }
                    },
                    icon: Icon(isDemoActive ? Icons.stop_circle : Icons.science),
                    label: Text(isDemoActive ? 'Parar Teste Demo' : 'Modo Demo (Sem Carro)'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isDemoActive ? Colors.orange : Colors.grey.shade700,
                      minimumSize: const Size.fromHeight(45),
                    ),
                  ),
                ],
              );
            },
          ),
          const Spacer(),
          ValueListenableBuilder<int?>(
            valueListenable: _obdService.temperature,
            builder: (context, temp, child) {
              return Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      Text(
                        'Temperatura do Arrefecimento',
                        style: TextStyle(fontSize: 20, color: Colors.grey),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  AnimatedBuilder(
                    animation: _alertColorAnim!,
                    builder: (context, child) {
                      return Text(
                        temp != null ? '$temp °C' : '-- °C',
                        style: TextStyle(
                          fontSize: 64,
                          fontWeight: FontWeight.bold,
                          color: _isAlerting && _alertVisual ? _alertColorAnim!.value : null,
                        ),
                      );
                    }
                  ),
                  if (_isAlerting && _alertVisual)
                    const Padding(
                       padding: EdgeInsets.only(top: 15),
                       child: Text(
                         'TEMPERATURA DE ARREFECIMENTO\nACIMA DO LIMITE DEFINIDO!', 
                         style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 16), 
                         textAlign: TextAlign.center
                       ),
                    ),
                  const SizedBox(height: 8),
                  // Ping indicator always shown below temperature
                  if (_pingAnimation != null)
                    AnimatedBuilder(
                      animation: _pingAnimation!,
                      builder: (context, child) {
                        return Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: _pingAnimation!.value,
                          ),
                        );
                      },
                    ),
                ],
              );
            },
          ),
          const Spacer(),
          if (_isOverlayActive)
              ElevatedButton.icon(
                onPressed: _closeOverlay,
                icon: const Icon(Icons.close),
                style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
                label: const Text('Desativar Janela Aberta'),
              )
          else 
            ElevatedButton.icon(
              onPressed: _openOverlay,
              icon: const Icon(Icons.layers),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.blueAccent),
              label: const Text('Ativar Janela Flutuante'),
            ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildSettings() {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(
            labelColor: Colors.blueAccent,
            unselectedLabelColor: Colors.grey,
            tabs: [
              Tab(text: 'Janela Flutuante'),
              Tab(text: 'Geral'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _buildOverlaySettings(),
                _buildGeneralSettings(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGeneralSettings() {
    return ListView(
      padding: const EdgeInsets.all(16.0),
      children: [
        ListTile(
          title: const Text('Conexão Bluetooth Padrão', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          subtitle: const Text('Altere o aparelho padrão e ligue a auto-conexão nas partidas.'),
          leading: const Icon(Icons.bluetooth_connected, color: Colors.blueAccent),
          trailing: const Icon(Icons.arrow_forward_ios, size: 18),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => const BluetoothSettingsScreen()),
            ).then((_) {
               // Atualiza a seleção caso o dispositivo default mude em Settings
               _loadDevices();
            });
          },
        ),
        const Divider(),
        ListTile(
          title: const Text('Configurações de Alerta', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.redAccent)),
          subtitle: const Text('Defina limite de temp. e ative alarmes visuais e sonoros.'),
          leading: const Icon(Icons.warning_amber_rounded, color: Colors.redAccent),
          trailing: const Icon(Icons.arrow_forward_ios, size: 18),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => AlertSettingsScreen(
                 onSettingsChanged: () async {
                    await _loadSettings();
                    _checkAlerts(forceRefreshTimer: true);
                    _broadcastState();
                 }
              )),
            ).then((_) {
               _loadSettings();
               _broadcastState();
            });
          },
        ),
        const Divider(),
        ListTile(
          title: const Text('Configurações do Relógio', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.blueAccent)),
          subtitle: const Text('Gerencie como o app abre no Wear OS e defina alarmes para o pulso.'),
          leading: const Icon(Icons.watch, color: Colors.blueAccent),
          trailing: const Icon(Icons.arrow_forward_ios, size: 18),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (context) => WatchSettingsScreen(wearService: _wearService)),
            );
          },
        ),
        const Divider(),
        SwitchListTile(
          title: const Text('Auto-Janela Flutuante', style: TextStyle(fontWeight: FontWeight.bold)),
          subtitle: const Text('Abrir e fechar a janela automaticamente ao conectar/desconectar do Bluetooth.'),
          value: _autoOverlay,
          onChanged: (val) {
            setState(() {
              _autoOverlay = val;
            });
            _saveSettings();
            if (val) {
               _onConnectionChanged(); // Check the status immediately when enabled
            }
          },
        ),
        const Divider(),
        SwitchListTile(
          title: const Text('Abrir Minimizado (Background)', style: TextStyle(fontWeight: FontWeight.bold)),
          subtitle: const Text('Coloca a tela do aplicativo em segundo plano logo após iniciar (útil para Boot em Multimídias).'),
          value: _startMinimized,
          onChanged: (val) {
            setState(() {
              _startMinimized = val;
            });
            _saveSettings();
          },
        ),
        const Divider(),
        SwitchListTile(
          title: const Text('Auto-Start no Modo Demo (Para Testes)', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.orangeAccent)),
          subtitle: const Text('Simula o carro automaticamente sem falhas, ativando a janela flutuante de teste assim que o app inicia na Rotina.'),
          value: _demoAutoStart,
          onChanged: (val) {
            setState(() {
              _demoAutoStart = val;
            });
            _saveSettings();
          },
        ),
      ],
    );
  }

  Widget _buildOverlaySettings() {
    return ListView(
      padding: const EdgeInsets.all(16.0),
      children: [
        SwitchListTile(
          title: const Text('Travar Janela (Modo Fantasma)', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.deepOrange)),
          subtitle: const Text('Trava a posição na tela e ignora todos os toques (Click-through).'),
          value: _isLocked,
          onChanged: _toggleLock,
        ),
        const Divider(),
        ListTile(
          title: const Text('Ajuste de Posição', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          subtitle: const Text('Alinhar ou usar o D-Pad para calibrar onde a janela flutuará na tela.'),
          leading: const Icon(Icons.pan_tool_alt, color: Colors.blueAccent),
          trailing: const Icon(Icons.arrow_forward_ios, size: 18),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => PositionSettingsScreen(isOverlayActive: _isOverlayActive),
              ),
            );
          },
        ),
        const Divider(),
        SwitchListTile(
          title: const Text('Ocultar Fundo (Estilo HUD)', style: TextStyle(fontWeight: FontWeight.bold)),
          subtitle: const Text('Remove totalmente a caixa preta, deixando apenas o texto.'),
          value: _hideBackground,
          onChanged: (val) {
            setState(() {
              _hideBackground = val;
            });
            _saveSettings();
            _broadcastState();
          },
        ),
        const Divider(),
        SwitchListTile(
          title: const Text('Mostrar Símbolo "°C"', style: TextStyle(fontWeight: FontWeight.bold)),
          value: _showUnit,
          onChanged: (val) {
            setState(() {
              _showUnit = val;
            });
            _saveSettings();
            _broadcastState();
          },
        ),
        const Divider(),
        SwitchListTile(
          title: const Text('Mostrar Indicador de Leitura', style: TextStyle(fontWeight: FontWeight.bold)),
          subtitle: const Text('Exibe a luz branca que pisca a cada atualização dos dados.'),
          value: _showPing,
          onChanged: (val) {
            setState(() {
              _showPing = val;
            });
            _saveSettings();
            _broadcastState();
          },
        ),
        const Divider(),
        if (_showPing) ...[
          ListTile(
            title: const Text('Efeito do Indicador', style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: const Text('Escolha o efeito na janela flutuante quando atualiza.'),
            trailing: DropdownButton<PingEffect>(
              value: _pingEffect,
              items: PingEffect.values
                  .map((e) => DropdownMenuItem(
                        value: e,
                        child: Text(e.toString().split('.').last),
                      ))
                  .toList(),
              onChanged: (val) {
                setState(() {
                  _pingEffect = val ?? PingEffect.none;
                });
                _saveSettings();
                _broadcastState();
              },
            ),
          ),
          const Divider(),
        ],
        const Text('Tamanho da Fonte', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        Slider(
          value: _fontSize,
          min: 12.0,
          max: 120.0,
          onChanged: (val) {
            setState(() {
              _fontSize = val;
            });
            _saveSettings();
            _broadcastState();
          },
        ),
        const Divider(),
        const Text('Opacidade do Fundo', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        Slider(
          value: _bgOpacity,
          min: 0.1,
          max: 1.0,
          onChanged: (val) {
            setState(() {
              _bgOpacity = val;
            });
            _saveSettings();
            _broadcastState();
          },
        ),
        const Divider(),
        const Text('Cor do Texto', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          children: [
            Colors.white,
            Colors.redAccent,
            Colors.greenAccent,
            Colors.cyanAccent,
            Colors.yellowAccent,
          ].map((color) {
            return GestureDetector(
              onTap: () {
                setState(() {
                  _textColor = color;
                });
                _saveSettings();
                _broadcastState();
              },
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: _textColor == color ? Colors.blue : Colors.transparent,
                    width: 3,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: 24),
        const Text('Cor de Fundo', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          children: [
            Colors.black,
            Colors.grey.shade900,
            Colors.blue.shade900,
            Colors.red.shade900,
            Colors.deepPurple.shade900,
          ].map((color) {
            return GestureDetector(
              onTap: () {
                setState(() {
                  _bgColor = color;
                });
                _saveSettings();
                _broadcastState();
              },
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: _bgColor == color ? Colors.blueAccent : Colors.transparent,
                    width: 3,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Monitor de Temp OBD2'),
        centerTitle: true,
      ),
      body: _currentIndex == 0 ? _buildDashboard() : _buildSettings(),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (index) {
          setState(() {
            _currentIndex = index;
          });
        },
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.dashboard),
            label: 'Painel',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.settings),
            label: 'Ajustes',
          ),
        ],
      ),
    );
  }
}
