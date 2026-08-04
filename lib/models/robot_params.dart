// Ultimo valor de kP/kD/tensao de motor/tensao de turbina que o app sabe
// que esta valendo no robo - null = nunca sobrescrito (usando o padrao
// do codigo). Atualizado tanto quando o app manda um comando quanto
// quando o robo responde uma consulta PS (tuning_screen.dart).
//
// So existe em memoria (nao persiste entre aberturas do app) - se o
// ESP32 reiniciar, os overrides dele somem e esse objeto pode ficar
// desatualizado ate a proxima consulta PS.
class RobotParams {
  double? kp;
  double? kd;
  double? motorVoltage;
  double? fanVoltage;

  RobotParams();

  RobotParams.copy(RobotParams other)
      : kp = other.kp,
        kd = other.kd,
        motorVoltage = other.motorVoltage,
        fanVoltage = other.fanVoltage;

  void reset() {
    kp = null;
    kd = null;
    motorVoltage = null;
    fanVoltage = null;
  }

  String describe({
    required String defaultKp,
    required String defaultKd,
    required String defaultMotorVoltage,
    required String defaultFanVoltage,
  }) {
    final kpText = kp?.toStringAsFixed(3) ?? '$defaultKp (padrao)';
    final kdText = kd?.toStringAsFixed(3) ?? '$defaultKd (padrao)';
    final motorText =
        motorVoltage != null ? '${motorVoltage!.toStringAsFixed(2)}V' : '$defaultMotorVoltage (padrao)';
    final fanText =
        fanVoltage != null ? '${fanVoltage!.toStringAsFixed(2)}V' : '$defaultFanVoltage (padrao)';
    return 'kP $kpText, kD $kdText, motor $motorText, turbina $fanText';
  }
}
