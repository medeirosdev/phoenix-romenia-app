import 'robot_params.dart';

// Registro de uma tentativa de corrida - guardado so na memoria da sessao
// atual do app (fecha o app, perde o historico). Criado quando o
// cronometro de corrida para (SP/EX ou desconexao), com uma copia dos
// parametros que estavam valendo naquela tentativa.
class RaceAttempt {
  final DateTime startedAt;
  final Duration elapsed;
  final RobotParams params;

  RaceAttempt({
    required this.startedAt,
    required this.elapsed,
    required this.params,
  });
}
