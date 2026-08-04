import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'core/app_theme.dart';
import 'core/ble_constants.dart';
import 'core/ble_service.dart';
import 'history_screen.dart';
import 'models/race_attempt.dart';
import 'models/robot_params.dart';
import 'tuning_screen.dart';

class RobotCommand {
  final String code;
  final String label;
  final IconData icon;
  // Comandos destrutivos (param corrida ou apagam a calibracao) pedem
  // confirmacao antes de mandar - facil de tocar sem querer no meio da
  // corrida com a adrenalina da competicao.
  final String? confirmMessage;

  const RobotCommand(
    this.code,
    this.label,
    this.icon, {
    this.confirmMessage,
  });

  bool get isDanger => confirmMessage != null;
}

// Mesmos comandos de codigo_romenia/firmware/lib/state_machine/state_machine.cpp
const List<RobotCommand> raceCommands = [
  RobotCommand('KO', 'Calibrar', Icons.tune_rounded),
  RobotCommand('ST', 'Iniciar corrida', Icons.play_arrow_rounded),
  RobotCommand('SP', 'Parar', Icons.stop_rounded),
  RobotCommand(
    'EX',
    'Sair',
    Icons.logout_rounded,
    confirmMessage: 'O robo vai parar e sair da corrida.',
  ),
  RobotCommand(
    'RF',
    'Reset calibracao',
    Icons.restart_alt_rounded,
    confirmMessage:
        'Isso apaga a calibracao salva. Vai ser preciso calibrar de novo antes de correr.',
  ),
];

const List<RobotCommand> diagnosticCommands = [
  RobotCommand('TM', 'Motores', Icons.precision_manufacturing_outlined),
  RobotCommand('TL', 'LEDs', Icons.lightbulb_outline_rounded),
  RobotCommand('TF', 'Sensores', Icons.sensors_rounded),
  RobotCommand('TN', 'Turbina', Icons.air_rounded),
  RobotCommand('TB', 'Bateria', Icons.battery_full_rounded),
];

class _LogEntry {
  final DateTime time;
  final String text;

  const _LogEntry(this.time, this.text);
}

class ControlScreen extends StatefulWidget {
  const ControlScreen({super.key});

  @override
  State<ControlScreen> createState() => _ControlScreenState();
}

class _ControlScreenState extends State<ControlScreen> {
  final BleService _ble = BleService();
  final List<_LogEntry> _log = [];
  BleConnectionState _state = BleConnectionState.disconnected;

  StreamSubscription<BleConnectionState>? _stateSub;
  StreamSubscription<String>? _dataSub;

  // Ultimo valor de kP/kD/tensao conhecido (atualizado pela TuningScreen,
  // que recebe esse mesmo objeto por referencia) - usado so pra anotar
  // no historico o que estava valendo em cada tentativa.
  final RobotParams _params = RobotParams();
  final List<RaceAttempt> _history = [];
  RobotParams? _currentAttemptParams;

  // Cronometro simples de corrida: comeca a contar quando o comando ST e
  // mandado, para quando SP/EX e mandado ou a conexao cai. E so uma
  // marcacao de tempo no app - nao reflete estado nenhum do robo, so
  // quando os comandos foram enviados.
  DateTime? _raceStartedAt;
  Timer? _raceTicker;

  @override
  void initState() {
    super.initState();
    _stateSub = _ble.connectionStateStream.listen((state) {
      final wasConnected = _state == BleConnectionState.connected;
      setState(() => _state = state);

      if (state != BleConnectionState.connected) {
        _stopRaceTimer();
      } else if (!wasConnected) {
        // Conexao nova - limpa o cronometro de uma sessao anterior, senao
        // fica mostrando um tempo congelado de uma corrida que ja acabou.
        setState(() => _raceStartedAt = null);
      }
    });
    _dataSub = _ble.receivedDataStream.listen((message) {
      _logEvent(message);
    });
  }

  @override
  void dispose() {
    _stateSub?.cancel();
    _dataSub?.cancel();
    _raceTicker?.cancel();
    _ble.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
      Permission.locationWhenInUse,
    ].request();

    _ble.connectByName();
  }

  void _logEvent(String text) {
    setState(() => _log.add(_LogEntry(DateTime.now(), text)));
  }

  void _clearLog() {
    setState(() => _log.clear());
  }

  Future<void> _copyLog() async {
    final text = _log
        .map((entry) => '${_formatTime(entry.time)}  ${entry.text}')
        .join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Log copiado')),
    );
  }

  void _stopRaceTimer() {
    // So registra no historico se o cronometro estava mesmo rodando (evita
    // duplicar se _stopRaceTimer() for chamado de novo sem uma corrida
    // nova no meio - ex.: SP seguido de uma desconexao).
    if (_raceTicker != null && _raceStartedAt != null && _currentAttemptParams != null) {
      _history.add(RaceAttempt(
        startedAt: _raceStartedAt!,
        elapsed: DateTime.now().difference(_raceStartedAt!),
        params: _currentAttemptParams!,
      ));
    }
    _raceTicker?.cancel();
    _raceTicker = null;
  }

  Future<void> _handleCommandTap(RobotCommand command) async {
    if (command.confirmMessage != null) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Confirmar "${command.label}"?'),
          content: Text(command.confirmMessage!),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(backgroundColor: AppColors.error),
              child: const Text('Confirmar'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    HapticFeedback.mediumImpact();

    try {
      await _ble.sendCommand(command.code);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Falha ao enviar "${command.code}"')),
      );
      return;
    }

    _logEvent('> ${command.code}');

    if (command.code == 'ST') {
      _stopRaceTimer();
      _currentAttemptParams = RobotParams.copy(_params);
      setState(() => _raceStartedAt = DateTime.now());
      _raceTicker = Timer.periodic(const Duration(seconds: 1), (_) {
        setState(() {});
      });
    } else if (command.code == 'SP' || command.code == 'EX') {
      _stopRaceTimer();
    }
  }

  Color get _statusColor {
    switch (_state) {
      case BleConnectionState.connected:
        return AppColors.success;
      case BleConnectionState.scanning:
      case BleConnectionState.connecting:
        return AppColors.info;
      case BleConnectionState.error:
        return AppColors.error;
      case BleConnectionState.disconnected:
        return AppColors.textSecondary;
    }
  }

  String get _statusLabel {
    switch (_state) {
      case BleConnectionState.connected:
        return 'Conectado a ${BleConstants.deviceName}';
      case BleConnectionState.scanning:
        return 'Procurando ${BleConstants.deviceName}...';
      case BleConnectionState.connecting:
        return 'Conectando...';
      case BleConnectionState.error:
        return 'Erro de conexao';
      case BleConnectionState.disconnected:
        return 'Desconectado';
    }
  }

  String get _raceElapsedLabel {
    final startedAt = _raceStartedAt;
    if (startedAt == null) return '--:--';
    final elapsed = DateTime.now().difference(startedAt);
    final minutes = elapsed.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = elapsed.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  String _formatTime(DateTime time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    final second = time.second.toString().padLeft(2, '0');
    return '$hour:$minute:$second';
  }

  @override
  Widget build(BuildContext context) {
    final connected = _state == BleConnectionState.connected;
    final busy = _state == BleConnectionState.scanning ||
        _state == BleConnectionState.connecting;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Phoenix RC-ROU'),
        actions: [
          IconButton(
            icon: const Icon(Icons.history_rounded),
            tooltip: 'Tentativas',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (context) => HistoryScreen(history: _history),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.equalizer_rounded),
            tooltip: 'Ajuste de teste',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (context) => TuningScreen(ble: _ble, params: _params),
                ),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            _buildStatusCard(connected, busy),
            const SizedBox(height: 24),
            _buildCommandSection(
              'Corrida',
              Icons.flag_rounded,
              raceCommands,
              connected,
              fullWidth: true,
            ),
            const SizedBox(height: 24),
            _buildCommandSection(
              'Diagnostico',
              Icons.build_rounded,
              diagnosticCommands,
              connected,
              fullWidth: false,
            ),
            const SizedBox(height: 24),
            _buildLog(),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusCard(bool connected, bool busy) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: _statusColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _statusLabel,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 8),
                if (busy) ...[
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 12),
                  TextButton(
                    onPressed: _ble.disconnect,
                    child: const Text('Cancelar'),
                  ),
                ] else
                  FilledButton.tonal(
                    onPressed: connected ? _ble.disconnect : _connect,
                    child: Text(connected ? 'Desconectar' : 'Conectar'),
                  ),
              ],
            ),
            if (_raceStartedAt != null) ...[
              const Divider(height: 24),
              Row(
                children: [
                  const Icon(Icons.timer_outlined,
                      size: 18, color: AppColors.textSecondary),
                  const SizedBox(width: 8),
                  Text(
                    _raceElapsedLabel,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _sectionHeader(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 16, color: AppColors.textSecondary),
        const SizedBox(width: 6),
        Text(
          title.toUpperCase(),
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w600,
            fontSize: 12,
            letterSpacing: 0.8,
          ),
        ),
      ],
    );
  }

  Widget _buildCommandSection(
    String title,
    IconData headerIcon,
    List<RobotCommand> commands,
    bool enabled, {
    required bool fullWidth,
  }) {
    final buttons = commands.map((command) {
      final onPressed = enabled ? () => _handleCommandTap(command) : null;

      if (command.isDanger) {
        final button = OutlinedButton.icon(
          onPressed: onPressed,
          icon: Icon(command.icon, size: 18),
          label: Text(command.label),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.error,
            side: const BorderSide(color: AppColors.error, width: 1.4),
          ),
        );
        return fullWidth
            ? SizedBox(width: double.infinity, child: button)
            : button;
      }

      final isPrimary = command.code == 'ST';
      final button = ElevatedButton.icon(
        onPressed: onPressed,
        icon: Icon(command.icon, size: 18),
        label: Text(command.label),
        style: isPrimary
            ? ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                disabledBackgroundColor: AppColors.card,
              )
            : null,
      );
      return fullWidth
          ? SizedBox(width: double.infinity, child: button)
          : button;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(title, headerIcon),
        const SizedBox(height: 10),
        if (fullWidth)
          Column(
            children: buttons
                .map((button) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: button,
                    ))
                .toList(),
          )
        else
          Wrap(spacing: 10, runSpacing: 10, children: buttons),
      ],
    );
  }

  Widget _buildLog() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: _sectionHeader('Mensagens', Icons.terminal_rounded)),
            if (_log.isNotEmpty) ...[
              TextButton(
                onPressed: _copyLog,
                style: TextButton.styleFrom(
                  minimumSize: Size.zero,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  foregroundColor: AppColors.textSecondary,
                ),
                child: const Text('Copiar'),
              ),
              TextButton(
                onPressed: _clearLog,
                style: TextButton.styleFrom(
                  minimumSize: Size.zero,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  foregroundColor: AppColors.textSecondary,
                ),
                child: const Text('Limpar'),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          height: 180,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.terminal,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.card),
          ),
          child: _log.isEmpty
              ? const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.terminal_rounded,
                          color: AppColors.textSecondary, size: 22),
                      SizedBox(height: 6),
                      Text(
                        'Nenhuma mensagem ainda',
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  reverse: true,
                  itemCount: _log.length,
                  itemBuilder: (context, index) {
                    final entry = _log[_log.length - 1 - index];
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: RichText(
                        text: TextSpan(
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 13,
                          ),
                          children: [
                            TextSpan(
                              text: '${_formatTime(entry.time)}  ',
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                              ),
                            ),
                            TextSpan(
                              text: entry.text,
                              style: const TextStyle(
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
