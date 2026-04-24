import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_overlay_window/flutter_overlay_window.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum PingEffect { none, glow, border, bgPulse }


class OverlayWidget extends StatefulWidget {
  const OverlayWidget({Key? key}) : super(key: key);

  @override
  State<OverlayWidget> createState() => _OverlayWidgetState();
}

class _OverlayWidgetState extends State<OverlayWidget> with TickerProviderStateMixin {
  String _temperature = ".";
  double _bgOpacity = 0.6;
  Color _textColor = Colors.white;
  Color _bgColor = Colors.black;
  bool _showUnit = true;
  double _fontSize = 28.0;
  bool _isHudMode = false;
  bool _isLocked = false;
  bool _showPing = true;
  PingEffect _pingEffect = PingEffect.none;
  bool _autoOverlay = false;
  bool _startMinimized = false;
  bool _demoAutoStart = false;
  
  bool _isAlerting = false;
  AnimationController? _alertBoxCtrl;
  Animation<Color?>? _alertBoxAnim;

  AnimationController? _glowCtrl;
  Animation<double>? _glowAnim;
  AnimationController? _borderCtrl;
  Animation<double>? _borderAnim;
  AnimationController? _bgPulseCtrl;
  Animation<double>? _bgPulseAnim;

  AnimationController? _pingController;
  Animation<Color?>? _pingAnimation;

  // Window bounds (Internal for Window Mode)
  int _width = 200;
  int _height = 100;

  @override
  void initState() {
    super.initState();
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

    _glowCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 150));
    _glowAnim = Tween<double>(begin: 0, end: 12).animate(CurvedAnimation(parent: _glowCtrl!, curve: Curves.easeOut));
    _borderCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 150));
    _borderAnim = Tween<double>(begin: 0, end: 2.5).animate(CurvedAnimation(parent: _borderCtrl!, curve: Curves.easeOut));
    _bgPulseCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 150));
    _bgPulseAnim = Tween<double>(begin: 0.0, end: 1.0).animate(CurvedAnimation(parent: _bgPulseCtrl!, curve: Curves.easeOut));
    
    _alertBoxCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 400));
    _alertBoxAnim = ColorTween(begin: Colors.red.withOpacity(0.9), end: Colors.transparent).animate(_alertBoxCtrl!);

    _loadSize();
    FlutterOverlayWindow.overlayListener.listen((event) async {
      if (event != null && event is String) {
        try {
          final data = jsonDecode(event);
          if (data is Map<String, dynamic>) {
            setState(() {
              if (data.containsKey('temp')) _temperature = data['temp'];
              if (data.containsKey('opacity')) _bgOpacity = (data['opacity'] as num).toDouble();
              if (data.containsKey('color')) _textColor = Color(data['color'] as int);
              if (data.containsKey('bgColor')) _bgColor = Color(data['bgColor'] as int);
              if (data.containsKey('showUnit')) _showUnit = data['showUnit'];
              if (data.containsKey('showPing')) _showPing = data['showPing'];
              if (data.containsKey('fontSize')) _fontSize = (data['fontSize'] as num).toDouble();
              if (data.containsKey('isHudMode')) _isHudMode = data['isHudMode'] as bool;
              if (data.containsKey('isLocked')) {
                bool newLockStatus = data['isLocked'] as bool;
                if (newLockStatus != _isLocked) {
                  _isLocked = newLockStatus;
                  if (_isLocked) {
                    FlutterOverlayWindow.updateFlag(OverlayFlag.clickThrough);
                  } else {
                    FlutterOverlayWindow.updateFlag(OverlayFlag.defaultFlag);
                  }
                }
              }
              if (data.containsKey('pingEffect')) {
                final effectStr = data['pingEffect'] as String;
                _pingEffect = PingEffect.values.firstWhere((e) => e.toString() == effectStr, orElse: () => PingEffect.none);
              }
              if (data.containsKey('ping')) {
                // trigger selected effect
                switch (_pingEffect) {
                  case PingEffect.glow:
                    _glowCtrl?.forward(from: 0.0).then((_) {
                      if (mounted) _glowCtrl?.reverse();
                    });
                    break;
                  case PingEffect.border:
                    _borderCtrl?.forward(from: 0.0).then((_) {
                      if (mounted) _borderCtrl?.reverse();
                    });
                    break;
                  case PingEffect.bgPulse:
                    _bgPulseCtrl?.forward(from: 0.0).then((_) {
                      if (mounted) _bgPulseCtrl?.reverse();
                    });
                    break;
                  default:
                    break;
                }
              }
              if (data.containsKey('isAlerting')) {
                bool alerting = data['isAlerting'] as bool;
                if (alerting != _isAlerting) {
                   _isAlerting = alerting;
                   if (_isAlerting) {
                      _alertBoxCtrl?.repeat(reverse: true);
                   } else {
                      _alertBoxCtrl?.stop();
                      _alertBoxCtrl?.reset();
                   }
                }
              }
            });
            FlutterOverlayWindow.resizeOverlay(_width, _height, !_isLocked);
          } else {
             setState(() {
              _temperature = event;
            });
          }
        } catch (e) {
           setState(() {
            _temperature = event;
          });
        }
      }
    });
  }

  Future<void> _loadSize() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    _width = prefs.getInt('overlay_width') ?? 200;
    _height = prefs.getInt('overlay_height') ?? 100;
    _bgOpacity = prefs.getDouble('bgOpacity') ?? 0.6;
    _bgColor = Color(prefs.getInt('bgColor') ?? Colors.black.value);
    _textColor = Color(prefs.getInt('textColor') ?? Colors.white.value);
    _showUnit = prefs.getBool('showUnit') ?? true;
    _showPing = prefs.getBool('showPing') ?? true;
    _fontSize = prefs.getDouble('fontSize') ?? 28.0;
    _isLocked = prefs.getBool('isLocked') ?? false;
    _isHudMode = prefs.getBool('hideBackground') ?? false;
    _autoOverlay = prefs.getBool('autoOverlay') ?? false;
    _startMinimized = prefs.getBool('startMinimized') ?? false;
    _demoAutoStart = prefs.getBool('demoAutoStart') ?? false;
    _pingEffect = PingEffect.values[prefs.getInt('pingEffect') ?? 0];
    
    WidgetsBinding.instance.addPostFrameCallback((_) async {
       await Future.delayed(const Duration(milliseconds: 300));
       FlutterOverlayWindow.resizeOverlay(_width, _height, !_isLocked);
    });
  }

  void _moveWindow(double dx, double dy) async {
    try {
      final pos = await FlutterOverlayWindow.getOverlayPosition();
      if (pos != null) {
        final newX = pos.x + dx;
        final newY = pos.y + dy;
        FlutterOverlayWindow.moveOverlay(OverlayPosition(newX, newY));
        
        final prefs = await SharedPreferences.getInstance();
        await prefs.setDouble('overlay_x', newX);
        await prefs.setDouble('overlay_y', newY);
      }
    } catch (_) {}
  }

  Widget _buildArrowButton(IconData icon, double dx, double dy) {
    return const SizedBox.shrink(); 
  }

  void _onPanStart(DragStartDetails details) {
    if (_isHudMode) return;
    FlutterOverlayWindow.resizeOverlay(_width, _height, false);
  }

  void _onPanUpdate(DragUpdateDetails details) {
    if (_isHudMode) return;
    setState(() {
      _width += details.delta.dx.toInt();
      _height += details.delta.dy.toInt();
      
      if (_width < 100) _width = 100;
      if (_height < 80) _height = 80;
    });
  }

  void _onPanEnd(DragEndDetails details) async {
    if (_isHudMode) return;
    FlutterOverlayWindow.resizeOverlay(_width, _height, true);
    
    FlutterOverlayWindow.shareData(jsonEncode({
      'overlay_width': _width,
      'overlay_height': _height,
    }));
    
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('overlay_width', _width);
    await prefs.setInt('overlay_height', _height);
    await prefs.setDouble('bgOpacity', _bgOpacity);
    await prefs.setInt('bgColor', _bgColor.value);
    await prefs.setInt('textColor', _textColor.value);
    await prefs.setBool('showUnit', _showUnit);
    await prefs.setBool('showPing', _showPing);
    await prefs.setDouble('fontSize', _fontSize);
    await prefs.setBool('isLocked', _isLocked);
    await prefs.setBool('hideBackground', _isHudMode);
    await prefs.setBool('autoOverlay', _autoOverlay);
    await prefs.setBool('startMinimized', _startMinimized);
    await prefs.setBool('demoAutoStart', _demoAutoStart);
    await prefs.setInt('pingEffect', _pingEffect.index);
    
    try {
      final pos = await FlutterOverlayWindow.getOverlayPosition();
      if (pos != null) {
        await prefs.setDouble('overlay_x', pos.x);
        await prefs.setDouble('overlay_y', pos.y);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _pingController?.dispose();
    _glowCtrl?.dispose();
    _borderCtrl?.dispose();
    _bgPulseCtrl?.dispose();
    _alertBoxCtrl?.dispose();
    super.dispose();
  }

  Widget _buildTemperatureContent() {
    Widget tempText = Text(
      _showUnit ? "$_temperature°C" : _temperature,
      style: TextStyle(
        color: _textColor,
        fontSize: _fontSize,
        fontWeight: FontWeight.bold,
        shadows: _isHudMode
            ? [const Shadow(color: Colors.black, blurRadius: 4, offset: Offset(2, 2))]
            : null,
      ),
    );

    if (!_showPing || _pingEffect == PingEffect.none) {
      return tempText;
    }

    switch (_pingEffect) {
      case PingEffect.glow:
        return AnimatedBuilder(
          animation: _glowAnim!,
          builder: (context, child) {
            return Text(
              _showUnit ? "$_temperature°C" : _temperature,
              style: TextStyle(
                color: _textColor,
                fontSize: _fontSize,
                fontWeight: FontWeight.bold,
                shadows: [
                  if (_isHudMode) const Shadow(color: Colors.black, blurRadius: 4, offset: Offset(2, 2)),
                  Shadow(color: Colors.white, blurRadius: _glowAnim!.value),
                ],
              ),
            );
          },
        );
      case PingEffect.border:
        return AnimatedBuilder(
          animation: _borderAnim!,
          builder: (context, child) {
            return Stack(
              alignment: Alignment.center,
              children: [
                Text(
                  _showUnit ? "$_temperature°C" : _temperature,
                  style: TextStyle(
                    fontSize: _fontSize,
                    fontWeight: FontWeight.bold,
                    foreground: Paint()
                      ..style = PaintingStyle.stroke
                      ..strokeWidth = _borderAnim!.value
                      ..color = Colors.white,
                  ),
                ),
                tempText,
              ],
            );
          },
        );
      case PingEffect.bgPulse:
        return AnimatedBuilder(
          animation: _bgPulseAnim!,
          builder: (context, child) {
            return Text(
              _showUnit ? "$_temperature°C" : _temperature,
              style: TextStyle(
                color: _textColor.withOpacity(1.0 - (_bgPulseAnim!.value * 0.6)), // Pisca mudando a transparência
                fontSize: _fontSize,
                fontWeight: FontWeight.bold,
                shadows: _isHudMode
                    ? [const Shadow(color: Colors.black, blurRadius: 4, offset: Offset(2, 2))]
                    : null,
              ),
            );
          },
        );
      default:
        return tempText;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _alertBoxAnim!,
              builder: (context, child) {
                return Container(
                  alignment: Alignment.center,
                  decoration: _isAlerting
                    ? BoxDecoration(
                        color: _alertBoxAnim!.value,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.redAccent, width: 3),
                      )
                    : (_isHudMode
                        ? null 
                        : BoxDecoration(
                            color: _bgColor.withOpacity(_bgOpacity),
                            borderRadius: BorderRadius.circular(12),
                          )),
                  child: _buildTemperatureContent(),
                );
              }
            ),
          ),
          
          if (!_isHudMode && !_isLocked) ...[
            Positioned(
              bottom: 0,
              right: 0,
              child: GestureDetector(
                onPanStart: _onPanStart,
                onPanUpdate: _onPanUpdate,
                onPanEnd: _onPanEnd,
                child: Container(
                  width: 60,
                  height: 60,
                  color: Colors.transparent, 
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
