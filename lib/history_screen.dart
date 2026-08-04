import 'package:flutter/material.dart';
import 'core/app_theme.dart';
import 'models/race_attempt.dart';

// Mostra as tentativas de corrida dessa sessao (mais recente primeiro),
// com o tempo e os parametros que estavam valendo em cada uma. Recebe a
// MESMA lista que a ControlScreen mantem (referencia, nao copia) - limpar
// aqui limpa la tambem, sem precisar de callback.
class HistoryScreen extends StatefulWidget {
  final List<RaceAttempt> history;

  const HistoryScreen({super.key, required this.history});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  void _clear() {
    setState(() => widget.history.clear());
  }

  String _formatElapsed(Duration elapsed) {
    final minutes = elapsed.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = elapsed.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  String _formatTime(DateTime time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    final attempts = widget.history.reversed.toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tentativas'),
        actions: [
          if (attempts.isNotEmpty)
            TextButton(
              onPressed: _clear,
              child: const Text('Limpar'),
            ),
        ],
      ),
      body: SafeArea(
        child: attempts.isEmpty
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'Nenhuma tentativa registrada ainda nessa sessao.\n'
                    'Toda vez que a corrida for parada, ela aparece aqui.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                ),
              )
            : ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: attempts.length,
                itemBuilder: (context, index) {
                  final attempt = attempts[index];
                  final number = attempts.length - index;
                  return Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                '#$number  ${_formatTime(attempt.startedAt)}',
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              const Spacer(),
                              Text(
                                _formatElapsed(attempt.elapsed),
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.primary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            attempt.params.describe(
                              defaultKp: '1.5',
                              defaultKd: '0.015',
                              defaultMotorVoltage: '1.2V',
                              defaultFanVoltage: '0V',
                            ),
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
