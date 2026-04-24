import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';

/// Serviço principal de comunicação OBD2 responsável por gerenciar a conexão Bluetooth,
/// enviar comandos PID (ex: temperatura) e interpretar as respostas hexadecimais do ELM327.
class ObdService {
  BluetoothConnection? _connection;
  StreamSubscription<Uint8List>? _streamSubscription;
  
  final ValueNotifier<int?> temperature = ValueNotifier<int?>(null);
  final ValueNotifier<bool> isConnected = ValueNotifier<bool>(false);
  final ValueNotifier<bool> isEcuConnected = ValueNotifier<bool>(false);
  final ValueNotifier<String> connectionStatus = ValueNotifier<String>('');
  final StreamController<void> dataPingStream = StreamController<void>.broadcast();
  
  DateTime? _lastDataTime;
  int _ecuReinitAttempts = 0;
  
  bool _isConnecting = false;
  bool get isConnecting => _isConnecting;
  
  Completer<void>? _initCompleter;
  StringBuffer _buffer = StringBuffer();
  bool _isWaitingResponse = false;
  Timer? _pollingTimer;
  Timer? _demoTimer;
  Timer? _reconnectTimer;
  
  bool _intentionalDisconnect = true;
  BluetoothDevice? _lastDevice;
  bool _isInitElm = false;

  // O '1' no final instrui o ELM327 a retornar os dados imediatamente após receber a 
  // primeira resposta, eliminando o tempo de espera (timeout do CAN bus) de ~200ms+
  static const String pidCoolantTemp = '01051\r';
  
  bool get isDemo => _demoTimer != null;

  /// Inicia o modo de demonstração, simulando dados de temperatura sem necessidade de um dispositivo OBD2 real.
  void startDemoMode() {
    disconnect();
    isConnected.value = true;
    isEcuConnected.value = true;
    int currentTemp = 85;
    
    _demoTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      // Simula flutuação realista de temperatura para fins de teste
      currentTemp += (DateTime.now().millisecond % 5) - 2; 
      if (currentTemp > 110) currentTemp = 110;
      if (currentTemp < 60) currentTemp = 60;
      
      dataPingStream.add(null);
      temperature.value = currentTemp;
    });
  }
  
  Future<List<BluetoothDevice>> getPairedDevices() async {
    return await FlutterBluetoothSerial.instance.getBondedDevices();
  }

  Future<void> connect(BluetoothDevice device) async {
    if (_isConnecting || isConnected.value) return;
    _isConnecting = true;
    
    int maxSeconds = 60;
    DateTime startTime = DateTime.now();

    // Timer dedicado puramente para atualizar o texto do HUD a cada 1 segundo em tempo real, 
    // já que o comando nativo de bluetooth bloqueia o loop por 4 a 5 segundos por tentativa.
    Timer uiTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!_isConnecting) {
         timer.cancel();
         return;
      }
      int elapsed = DateTime.now().difference(startTime).inSeconds;
      int remaining = maxSeconds - elapsed;
      if (remaining > 0) {
         connectionStatus.value = 'Tentando conectar... ($remaining s restantes)';
      }
    });

    while (_isConnecting && !isConnected.value) {
      int elapsed = DateTime.now().difference(startTime).inSeconds;
      if (elapsed >= maxSeconds) {
        connectionStatus.value = 'Falha: Não foi possível conectar após 1 minuto.';
        _isConnecting = false;
        break;
      }

      try {
        _connection = await BluetoothConnection.toAddress(device.address).timeout(const Duration(seconds: 4));

        
        if (!_isConnecting) {
          _connection?.dispose();
          break;
        }
        
        isConnected.value = true;
        _intentionalDisconnect = false;
        _lastDevice = device;
        _streamSubscription = _connection!.input!.listen(_onDataReceived, onDone: () {
           if (isConnected.value) disconnect(intentional: false);
        }, onError: (e) {
           if (isConnected.value) disconnect(intentional: false);
        });
        
        await _initializeElm327();
        
        isEcuConnected.value = true;
        _lastDataTime = DateTime.now();
        _ecuReinitAttempts = 0;
        
        _startPolling();
        
        connectionStatus.value = 'Conectado com sucesso!';
        _isConnecting = false;
        break;
      } catch (e) {
        if (_isConnecting) {
           await Future.delayed(const Duration(milliseconds: 1500));
        }
      }
    }
    
    // Se saiu do loop e não conectou, agenda uma nova tentativa no futuro se for auto-reconnect
    if (!_isConnecting && !isConnected.value && !_intentionalDisconnect && _lastDevice != null) {
       _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    if (_intentionalDisconnect || _lastDevice == null) return;
    connectionStatus.value = 'Conexão perdida. Tentando reconectar...';
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 5), () {
      if (!isConnected.value && !_isConnecting) {
        connect(_lastDevice!);
      }
    });
  }

  void _onDataReceived(Uint8List data) {
    String chunk = ascii.decode(data, allowInvalid: true);
    _buffer.write(chunk);
    
    // Processa a resposta se terminar com o prompt do ELM327 (>) indicando fim da transmissão
    if (_buffer.toString().contains('>')) {
      String response = _buffer.toString();
      _buffer.clear();
      _isWaitingResponse = false;
      _processResponse(response);
    } else if (_buffer.length > 1024) {
      _buffer.clear(); // Previne vazamento de memória caso lixo seja recebido sem um prompt '>'
    }
  }

  void _processResponse(String response) {
    // Limpa a resposta removendo espaços, quebras de linhas e os símbolos de prompt
    String cleanResponse = response.replaceAll(RegExp(r'[\r\n\s>]'), '').toUpperCase();
    
    // Busca pelo padrão 41 05 (41 = resposta para dados atuais, 05 = PID da Temperatura)
    if (cleanResponse.contains('4105')) {
      int idx = cleanResponse.indexOf('4105');
      if (cleanResponse.length >= idx + 6) {
        String hexByteList = cleanResponse.substring(idx + 4, idx + 6);
        try {
          int byteA = int.parse(hexByteList, radix: 16);
          // A fórmula padrão do OBD2 para temperatura do líquido de arrefecimento é: A - 40
          int tempC = byteA - 40;
          temperature.value = tempC;
          dataPingStream.add(null);
          _lastDataTime = DateTime.now();
          if (!isEcuConnected.value) {
            isEcuConnected.value = true;
            connectionStatus.value = 'Conectado com sucesso!';
            _ecuReinitAttempts = 0;
          }
        } catch (e) {
          debugPrint('Erro ao converter hexadecimal: $e');
        }
      }
    }
  }

  Future<void> _initializeElm327() async {
    if (_isInitElm) return;
    _isInitElm = true;
    
    final initCommands = [
      'ATZ\r',    // Reset interno do adaptador
      'ATE0\r',   // Desliga o eco de retorno de comandos (Crucial para velocidade)
      'ATL0\r',   // Desliga a quebra de linha nos retornos
      'ATS0\r',   // Remove espaços vazios na resposta
      'ATH0\r',   // Desliga cabeçalhos longos do protocolo CAN/Lin
      'ATSP0\r'   // Define o protocolo para busca Automática (Funciona na maioria dos veículos)
    ];

    for (var cmd in initCommands) {
      _sendCommand(cmd);
      // Aguarda um pouco entre cada comando para dar tempo pro processador do ELM processá-los.
      // O Reset inicial (ATZ) em adaptadores baratos/clonados pode levar até 2 segundos
      await Future.delayed(Duration(milliseconds: cmd.contains('ATZ') ? 2000 : 500));
    }
    
    _isInitElm = false;
  }

  void _sendCommand(String command) {
    if (_connection?.isConnected ?? false) {
      _connection!.output.add(ascii.encode(command));
      _connection!.output.allSent;
    }
  }

  void _startPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (_connection?.isConnected ?? false) {
        if (_isInitElm) return; // Aguarda a inicialização dos comandos AT terminar antes de rodar buscar
        
        if (_lastDataTime != null && DateTime.now().difference(_lastDataTime!).inSeconds > 10) {
           if (isEcuConnected.value) {
             isEcuConnected.value = false;
             temperature.value = null; // Reseta UI da temperatura
             connectionStatus.value = 'ECU Desconectada. Reconectando...';
           }
           
           _ecuReinitAttempts++;
           _isWaitingResponse = false;
           if (_ecuReinitAttempts % 2 == 1) { 
               // Tenta sincronizar a comunicação novamente a cada 6s
               _initializeElm327(); 
           } else {
               _isWaitingResponse = true;
               _sendCommand(pidCoolantTemp);
           }
        } else {
           if (!_isWaitingResponse) {
               _isWaitingResponse = true;
               _sendCommand(pidCoolantTemp);
           }
        }
      } else {
        disconnect(intentional: false);
      }
    });
  }

  void disconnect({bool intentional = true}) {
    _isConnecting = false;
    
    if (intentional) {
       _intentionalDisconnect = true;
       _lastDevice = null;
       connectionStatus.value = isConnected.value ? 'Desconectado' : 'Conexão Cancelada';
    } else if (_lastDevice != null) {
       _scheduleReconnect();
    }
    
    _isWaitingResponse = false;
    _reconnectTimer?.cancel();
    if (intentional) _reconnectTimer = null;
    
    _demoTimer?.cancel();
    _demoTimer = null;
    
    _pollingTimer?.cancel();
    _pollingTimer = null;
    
    _streamSubscription?.cancel();
    _streamSubscription = null;
    
    _connection?.close();
    _connection = null;
    
    isConnected.value = false;
    isEcuConnected.value = false;
    temperature.value = null;
    _lastDataTime = null;
    _ecuReinitAttempts = 0;
  }
}
