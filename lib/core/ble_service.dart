import 'dart:async';
import 'dart:convert';
import 'package:flutter_reactive_ble/flutter_reactive_ble.dart';
import 'ble_constants.dart';

enum BleConnectionState {
  disconnected,
  scanning,
  connecting,
  connected,
  error,
}

// Servico BLE bem direto: procura pelo robo pelo nome, conecta e permite
// mandar comando / ouvir o que ele manda de volta. Sem lista de
// dispositivos, sem reconexao automatica - o app so fala com um robo.
class BleService {
  final FlutterReactiveBle _ble = FlutterReactiveBle();

  BleConnectionState _connectionState = BleConnectionState.disconnected;

  StreamSubscription<DiscoveredDevice>? _scanSubscription;
  StreamSubscription<ConnectionStateUpdate>? _connectionSubscription;
  StreamSubscription<List<int>>? _notifySubscription;

  final _connectionStateController =
      StreamController<BleConnectionState>.broadcast();
  final _receivedDataController = StreamController<String>.broadcast();

  QualifiedCharacteristic? _messageCharacteristic;

  BleConnectionState get connectionState => _connectionState;
  bool get isConnected => _connectionState == BleConnectionState.connected;

  Stream<BleConnectionState> get connectionStateStream =>
      _connectionStateController.stream;
  Stream<String> get receivedDataStream => _receivedDataController.stream;

  // Procura o robo pelo nome e conecta assim que encontrar.
  void connectByName() {
    // Cancela qualquer scan ou tentativa de conexao anterior ainda ativa -
    // sem isso, uma tentativa antiga podia emitir estado (ex.: error) por
    // cima do novo scan, causando estado inconsistente na tela.
    _scanSubscription?.cancel();
    _connectionSubscription?.cancel();
    _updateConnectionState(BleConnectionState.scanning);

    _scanSubscription = _ble
        .scanForDevices(withServices: [], scanMode: ScanMode.lowLatency)
        .listen(
      (device) {
        if (device.name == BleConstants.deviceName) {
          _scanSubscription?.cancel();
          _connectToDevice(device.id);
        }
      },
      onError: (_) => _updateConnectionState(BleConnectionState.error),
    );

    Future.delayed(BleConstants.scanTimeout, () {
      if (_connectionState == BleConnectionState.scanning) {
        _scanSubscription?.cancel();
        _updateConnectionState(BleConnectionState.disconnected);
      }
    });
  }

  void _connectToDevice(String deviceId) {
    _updateConnectionState(BleConnectionState.connecting);

    _connectionSubscription?.cancel();
    _connectionSubscription = _ble
        .connectToDevice(
      id: deviceId,
      connectionTimeout: BleConstants.connectionTimeout,
    )
        .listen(
      (update) async {
        switch (update.connectionState) {
          case DeviceConnectionState.connected:
            await _onConnected(deviceId);
            break;
          case DeviceConnectionState.disconnected:
            _onDisconnected();
            break;
          case DeviceConnectionState.connecting:
            _updateConnectionState(BleConnectionState.connecting);
            break;
          case DeviceConnectionState.disconnecting:
            break;
        }
      },
      onError: (_) => _updateConnectionState(BleConnectionState.error),
    );
  }

  Future<void> _onConnected(String deviceId) async {
    _messageCharacteristic = QualifiedCharacteristic(
      serviceId: BleConstants.serviceUuid,
      characteristicId: BleConstants.messageCharacteristicUuid,
      deviceId: deviceId,
    );

    try {
      await _ble.requestMtu(deviceId: deviceId, mtu: BleConstants.mtuSize);
    } catch (_) {
      // Alguns celulares nao aceitam MTU customizado - segue com o padrao.
    }

    _notifySubscription?.cancel();
    _notifySubscription =
        _ble.subscribeToCharacteristic(_messageCharacteristic!).listen(
      (data) {
        if (data.isNotEmpty) {
          _receivedDataController.add(utf8.decode(data));
        }
      },
      onError: (_) {},
    );

    _updateConnectionState(BleConnectionState.connected);
  }

  void _onDisconnected() {
    _notifySubscription?.cancel();
    _notifySubscription = null;
    _messageCharacteristic = null;
    _updateConnectionState(BleConnectionState.disconnected);
  }

  void disconnect() {
    _scanSubscription?.cancel();
    _connectionSubscription?.cancel();
    _notifySubscription?.cancel();
    _scanSubscription = null;
    _connectionSubscription = null;
    _notifySubscription = null;
    _messageCharacteristic = null;
    _updateConnectionState(BleConnectionState.disconnected);
  }

  // Comandos terminam em \r, mesmo protocolo que o firmware espera
  // (state_machine.cpp - read_bluetooth_message()).
  Future<void> sendCommand(String command) async {
    if (_messageCharacteristic == null || !isConnected) return;
    await _ble.writeCharacteristicWithResponse(
      _messageCharacteristic!,
      value: utf8.encode('$command\r'),
    );
  }

  void _updateConnectionState(BleConnectionState state) {
    _connectionState = state;
    _connectionStateController.add(state);
  }

  void dispose() {
    _scanSubscription?.cancel();
    _connectionSubscription?.cancel();
    _notifySubscription?.cancel();
    _connectionStateController.close();
    _receivedDataController.close();
  }
}
