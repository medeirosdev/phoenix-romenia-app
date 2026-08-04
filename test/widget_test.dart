// Teste de widget completo (pumpWidget da tela de controle) precisaria de
// um platform channel de Bluetooth mockado, que o flutter_reactive_ble nao
// oferece nos testes padrao - por isso o teste fica nesse nivel, so
// conferindo a lista de comandos que o app manda pro robo.
import 'package:flutter_test/flutter_test.dart';

import 'package:app_romenia/control_screen.dart';

void main() {
  test('comandos de corrida batem com o protocolo do firmware', () {
    final codes = raceCommands.map((c) => c.code).toList();
    expect(codes, ['KO', 'ST', 'SP', 'EX', 'RF']);
  });

  test('comandos de diagnostico batem com o protocolo do firmware', () {
    final codes = diagnosticCommands.map((c) => c.code).toList();
    expect(codes, ['TM', 'TL', 'TF', 'TN', 'TB']);
  });
}
