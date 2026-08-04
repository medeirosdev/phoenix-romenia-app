import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'core/app_theme.dart';
import 'core/ble_service.dart';
import 'models/robot_params.dart';

class _TuningField {
  final String label;
  final String command;
  final String hint;
  final TextEditingController controller = TextEditingController();

  _TuningField(this.label, this.command, this.hint);
}

// Parseia a resposta do comando PS: "KP=1.500 KD=0.015 MV=1.20V FV=0.00V".
final RegExp _statusPattern = RegExp(
  r'KP=([\-\d.]+)\s+KD=([\-\d.]+)\s+MV=([\-\d.]+)V\s+FV=([\-\d.]+)V',
);

// Tela de ajuste de teste: manda kP/kD, tensao do motor e tensao da
// turbina pro robo por Bluetooth, pra testar sem recompilar/regravar o
// firmware. Campo vazio = nao manda nada pra esse parametro (o robo
// continua usando o valor fixo do codigo - ver PLANEJAMENTO.md secao 8).
// Recebe o BleService e o RobotParams da ControlScreen em vez de criar o
// proprio - o service pra nao abrir uma segunda conexao BLE, o params
// pra ControlScreen saber o que estava valendo quando anotar uma
// tentativa no historico.
//
// SEM campo de kI de proposito: o termo integral existe em
// controllers.cpp (kI * accumulated_error), mas o time nunca usou de
// verdade (fica em 0.0, so inerte) e accumulated_error nao tem
// anti-windup - deixar facil de ativar por aqui sem esse limite e
// arriscado (correcao podia disparar). O comando KI continua existindo
// no firmware pra quem editar o codigo direto, so nao fica exposto aqui.
class TuningScreen extends StatefulWidget {
  final BleService ble;
  final RobotParams params;

  const TuningScreen({super.key, required this.ble, required this.params});

  @override
  State<TuningScreen> createState() => _TuningScreenState();
}

class _TuningScreenState extends State<TuningScreen> {
  late final List<_TuningField> _pidFields = [
    _TuningField('kP', 'KP', 'padrao do codigo: 1.5'),
    _TuningField('kD', 'KD', 'padrao do codigo: 0.015'),
  ];

  late final List<_TuningField> _powerFields = [
    _TuningField('Tensao do motor (V)', 'MV', 'padrao do codigo: 1.2V'),
    _TuningField(
      'Tensao da turbina (V)',
      'FV',
      'padrao do codigo: 0V (desligada)',
    ),
  ];

  BleConnectionState _state = BleConnectionState.disconnected;
  StreamSubscription<BleConnectionState>? _stateSub;
  StreamSubscription<String>? _dataSub;

  bool _queryingStatus = false;
  Timer? _queryTimeout;

  @override
  void initState() {
    super.initState();
    _state = widget.ble.connectionState;
    _stateSub = widget.ble.connectionStateStream.listen((state) {
      setState(() => _state = state);
    });
    _dataSub = widget.ble.receivedDataStream.listen(_onMessage);

    if (_connected) _queryStatus();
  }

  @override
  void dispose() {
    _stateSub?.cancel();
    _dataSub?.cancel();
    _queryTimeout?.cancel();
    for (final field in [..._pidFields, ..._powerFields]) {
      field.controller.dispose();
    }
    super.dispose();
  }

  bool get _connected => _state == BleConnectionState.connected;

  void _onMessage(String message) {
    final match = _statusPattern.firstMatch(message);
    if (match == null) return;

    setState(() {
      widget.params.kp = double.tryParse(match.group(1)!);
      widget.params.kd = double.tryParse(match.group(2)!);
      widget.params.motorVoltage = double.tryParse(match.group(3)!);
      widget.params.fanVoltage = double.tryParse(match.group(4)!);
      _queryingStatus = false;
    });
    _queryTimeout?.cancel();
  }

  Future<void> _queryStatus() async {
    setState(() => _queryingStatus = true);
    _queryTimeout?.cancel();
    _queryTimeout = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _queryingStatus = false);
    });
    await widget.ble.sendCommand('PS');
  }

  Future<void> _apply() async {
    final fields = [..._pidFields, ..._powerFields];
    var sentCount = 0;

    for (final field in fields) {
      final text = field.controller.text.trim();
      if (text.isEmpty) continue;

      final parsed = double.tryParse(text.replaceAll(',', '.'));
      if (parsed == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('"${field.label}" nao e um numero valido')),
        );
        return;
      }

      await widget.ble.sendCommand('${field.command}$parsed');
      _applyToParams(field.command, parsed);
      sentCount++;
    }

    if (!mounted) return;
    HapticFeedback.mediumImpact();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          sentCount == 0
              ? 'Nenhum campo preenchido - nada foi enviado'
              : '$sentCount parametro(s) enviado(s) - aplica no proximo ST',
        ),
      ),
    );
  }

  void _applyToParams(String command, double value) {
    switch (command) {
      case 'KP':
        widget.params.kp = value;
        break;
      case 'KD':
        widget.params.kd = value;
        break;
      case 'MV':
        widget.params.motorVoltage = value;
        break;
      case 'FV':
        widget.params.fanVoltage = value;
        break;
    }
  }

  Future<void> _reset() async {
    await widget.ble.sendCommand('PR');
    widget.params.reset();
    for (final field in [..._pidFields, ..._powerFields]) {
      field.controller.clear();
    }
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Parametros resetados pro padrao do codigo')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ajuste de teste')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (!_connected) _buildDisconnectedNotice(),
            _buildCurrentStatusCard(),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Valores de teste de bancada - somem se o robo desligar. '
                  'Campo vazio mantem o valor do codigo. Aplicam no proximo '
                  'comando ST.',
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
              ),
            ),
            const SizedBox(height: 20),
            _buildSection('PID', _pidFields),
            const SizedBox(height: 20),
            _buildSection('Motor e turbina', _powerFields),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _connected ? _reset : null,
                    child: const Text('Resetar'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _connected ? _apply : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: AppColors.card,
                    ),
                    child: const Text('Aplicar'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrentStatusCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const Icon(Icons.info_outline_rounded,
                size: 18, color: AppColors.textSecondary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Valores atuais no robo: ${widget.params.describe(
                  defaultKp: '1.5',
                  defaultKd: '0.015',
                  defaultMotorVoltage: '1.2V',
                  defaultFanVoltage: '0V',
                )}',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                ),
              ),
            ),
            const SizedBox(width: 8),
            if (_queryingStatus)
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              IconButton(
                icon: const Icon(Icons.refresh_rounded, size: 20),
                tooltip: 'Consultar valores atuais',
                onPressed: _connected ? _queryStatus : null,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDisconnectedNotice() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: const [
              Icon(Icons.bluetooth_disabled_rounded,
                  size: 18, color: AppColors.textSecondary),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Conecte no robo pra mandar valores de teste',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSection(String title, List<_TuningField> fields) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title.toUpperCase(),
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w600,
            fontSize: 12,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 10),
        ...fields.map((field) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TextField(
                controller: field.controller,
                enabled: _connected,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                decoration: InputDecoration(
                  labelText: field.label,
                  hintText: field.hint,
                  filled: true,
                  fillColor: AppColors.card,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            )),
      ],
    );
  }
}
