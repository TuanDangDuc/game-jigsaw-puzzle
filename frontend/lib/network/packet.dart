
import 'dart:typed_data';

class Packet {
    final int type;
    final Map<String, dynamic>? json;
    final Uint8List? rawBytes;

    const Packet({
        required this.type,
        this.json,
        this.rawBytes
    });
}