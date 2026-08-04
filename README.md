# Phoenix RC-ROU — App

Aplicativo Android de controle do robô **Phoenix RC-ROU**, feito para a equipe
Phoenix levar para a pista na competição **RC Romênia**. Conecta no robô por
Bluetooth Low Energy e manda os comandos que o firmware já entende — sem
tela supérflua, sem configuração escondida, só o que é preciso apertar
antes, durante e depois de uma corrida.

Construído em Flutter, com a mesma identidade visual do `app_phoenix`
(irmão mais velho, feito para a robô Bia), mas reduzido ao essencial de
propósito: um app pequeno é um app fácil de confiar na hora da prova.

---

## O que ele faz

| | |
|---|---|
| **Conexão automática** | Procura o robô pelo nome (`Phoenix RC-ROU`) e conecta sozinho — sem lista de dispositivos para escolher. |
| **Comandos de corrida** | Calibrar, iniciar, parar, sair e resetar a calibração salva, com confirmação antes das ações que não têm volta. |
| **Diagnóstico de bancada** | Testa motores, LEDs, sensores frontais, turbina e bateria sem precisar do Serial Monitor. |
| **Cronômetro de tentativa** | Marca o tempo a partir do comando de início, para comparar corridas sem cronômetro à parte. |
| **Log com horário** | Toda mensagem do robô — e todo comando enviado — fica registrado com o horário exato. |
| **Feedback tátil** | Cada comando enviado vibra o celular, confirmação sem precisar tirar os olhos da pista. |
| **Ajuste de teste** | Manda `kP`/`kD` e a tensão de motor/turbina pro robô testar sem precisar recompilar o firmware — campo vazio mantém o valor do código. Sem campo de `kI` de propósito: o termo integral existe no firmware mas nunca foi usado de verdade e não tem anti-windup. |
| **Valores atuais do robô** | A tela de ajuste consulta o robô (comando `PS`) e mostra o que está valendo de verdade agora — útil se o ESP32 reiniciou e perdeu os overrides. |
| **Histórico de tentativas** | Cada corrida parada vira uma entrada com o tempo e os parâmetros usados naquela tentativa, pra comparar sem anotar em outro lugar (dura só a sessão do app). |
| **Copiar o log** | Um toque copia todas as mensagens da tela pra área de transferência, pronto pra colar num relatório de bug. |

## Comandos

Os mesmos comandos que o firmware entende (`firmware/lib/state_machine/state_machine.cpp`):

| Comando | Ação | Confirmação |
|:---:|---|:---:|
| `KO` | Calibra os sensores frontais e salva na EEPROM | |
| `ST` | Inicia a corrida | |
| `SP` | Para a corrida | |
| `EX` | Sai para o estado parado | sim |
| `RF` | Apaga a calibração salva (fábrica) | sim |
| `TM` | Testa os motores | |
| `TL` | Testa os LEDs | |
| `TF` | Testa os sensores frontais | |
| `TN` | Testa a turbina | |
| `TB` | Testa a bateria | |
| `KP<v>` / `KD<v>` | Sobrescreve o ganho do PID pro próximo `ST` (tela de ajuste) | |
| `MV<v>` | Sobrescreve a tensão base do motor (V) pro próximo `ST` (tela de ajuste) | |
| `FV<v>` | Define a tensão da turbina durante a corrida (V, 0 = desligada, tela de ajuste) | |
| `PR` | Reseta `KP`/`KD`/`MV`/`FV` pro padrão do código (tela de ajuste) | |
| `PS` | Consulta os valores atuais de `KP`/`KD`/`MV`/`FV` (tela de ajuste) | |

O firmware também aceita `KI<v>` (mesmo protocolo), mas o app não expõe
esse campo — ver nota acima.

Os comandos de diagnóstico (`TM`–`TB`) só ficam disponíveis fora da corrida
— testar motor no meio de uma tentativa não faz sentido. Os de ajuste
(`KP`–`FV`, `PR`, `PS`) não são salvos em lugar nenhum — somem se o robô
desligar, por isso ficam numa tela separada da corrida.

## Por dentro

```
lib/
├── main.dart                  ponto de entrada, tema e MaterialApp
├── splash_screen.dart         tela de abertura com o logo da equipe
├── control_screen.dart        tela principal: status, comandos e log
├── tuning_screen.dart         ajuste de PID e tensão de motor/turbina
├── history_screen.dart        histórico de tentativas da sessão
├── models/
│   ├── robot_params.dart      último valor conhecido de kP/kD/tensões
│   └── race_attempt.dart      uma entrada do histórico
└── core/
    ├── ble_constants.dart     nome do robô e UUIDs do serviço BLE
    ├── ble_service.dart       scan, conexão, envio e recebimento
    └── app_theme.dart         paleta e tema escuro
```

Quatro telas, uma conexão Bluetooth só: `control_screen.dart` cria o
`BleService`, o `RobotParams` e a lista de tentativas, e passa essas
instâncias por referência pra `tuning_screen.dart` (BLE + params) e
`history_screen.dart` (lista de tentativas) — evita abrir uma segunda
conexão e mantém os dados sincronizados entre as telas sem precisar de
gerenciador de estado. O nome do dispositivo e os UUIDs em
`ble_constants.dart` precisam continuar idênticos aos definidos em
`firmware/lib/bluetooth/bluetooth.h` — mudou de um lado, muda do outro.

## Rodando localmente

```bash
flutter pub get
flutter run
```

Exige um celular Android com Bluetooth Low Energy. Na primeira conexão o
sistema vai pedir permissão de Bluetooth e de localização (exigência do
próprio Android para escanear dispositivos BLE, não é usada para nada
além disso).

## Gerando o instalável

```bash
flutter build apk --release
```

O `.apk` sai em `build/app/outputs/flutter-apk/app-release.apk`, pronto
para copiar para o celular ou instalar via `flutter install` com o
aparelho em depuração USB.

## O que fica de fora, de propósito

Sem tela de telemetria ou gráfico de sensores, sem linha virtual. Não
porque seriam difíceis — porque um app de competição ganha em
confiabilidade perdendo em funcionalidade. Esses recursos, quando
necessários, continuam disponíveis pelo Serial Monitor do firmware (veja
`../firmware/README.md`).

---

Firmware irmão deste app: [`phoenix-romenia-code`](https://github.com/medeirosdev/phoenix-romenia-code).
