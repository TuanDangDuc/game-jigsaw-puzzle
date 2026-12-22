
import 'package:frontend/network/packet.dart';

abstract interface class SocketService {
  Future<void> connect(String host, int port);
  void send(int type, Map<String, dynamic> payload);
  Stream<Packet> get onPacket;
  Future<void> disconnect();
}