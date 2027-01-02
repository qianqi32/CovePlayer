import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'mcp_models.dart';

const _type = '_coveplayer-mcp._tcp.local';
List<int> _word(int value) => [value >> 8, value & 255];
List<int> _name(String value) => [
  for (final part in value.split('.')) ...[part.length, ...ascii.encode(part)],
  0,
];

Uint8List mcpAdvertisement(
  String platform,
  String version,
  String address,
  int port, {
  int ttl = 120,
}) {
  final host = 'cove-${address.replaceAll('.', '-')}.local';
  final instance =
      'CovePlayer-$platform-${address.replaceAll('.', '-')}.$_type';
  List<int> record(String owner, int type, List<int> bytes) => [
    ..._name(owner),
    ..._word(type),
    ..._word(type == 12 ? 1 : 0x8001),
    0,
    0,
    ..._word(ttl),
    ..._word(bytes.length),
    ...bytes,
  ];
  final fields = [
    'name=CovePlayer',
    'platform=$platform',
    'version=$version',
    'path=/mcp',
    'auth=bearer',
  ];
  return Uint8List.fromList([
    0,
    0,
    132,
    0,
    0,
    0,
    0,
    4,
    0,
    0,
    0,
    0,
    ...record(_type, 12, _name(instance)),
    ...record(instance, 33, [0, 0, 0, 0, ..._word(port), ..._name(host)]),
    ...record(instance, 16, [
      for (final s in fields) ...[s.length, ...ascii.encode(s)],
    ]),
    ...record(host, 1, InternetAddress(address).rawAddress),
  ]);
}

Future<List<({String name, String ip})>> mcpAddresses() async => [
  for (final iface in await NetworkInterface.list(
    type: InternetAddressType.IPv4,
  ))
    for (final ip in iface.addresses)
      if (!ip.isLoopback &&
          (privateAddress(ip.address) || overlayAddress(ip.address)))
        (name: iface.name, ip: ip.address),
];

class McpMdns {
  RawDatagramSocket? socket;
  Timer? timer;
  void Function(int)? announce;
  Future<void> start(
    String platform,
    String version,
    int port,
    String ip,
    void Function() failed,
  ) async {
    final group = InternetAddress('224.0.0.251');
    final iface = (await NetworkInterface.list(type: InternetAddressType.IPv4))
        .firstWhere((i) => i.addresses.any((a) => a.address == ip));
    final udp = await RawDatagramSocket.bind(
      InternetAddress.anyIPv4,
      5353,
      reuseAddress: true,
    );
    socket = udp;
    udp.multicastHops = 255;
    udp.joinMulticast(group, iface);
    void send(int ttl) {
      try {
        udp.send(
          mcpAdvertisement(platform, version, ip, port, ttl: ttl),
          group,
          5353,
        );
      } on Object {
        failed();
      }
    }

    announce = send;
    udp.listen((event) {
      if (event != RawSocketEvent.read) return;
      final msg = udp.receive();
      if (msg == null ||
          !privateAddress(msg.address.address) ||
          msg.data.length < 12 ||
          msg.data[2] & 128 != 0) {
        return;
      }
      final question = latin1.decode(msg.data).toLowerCase();
      if (question.contains('_coveplayer-mcp') ||
          question.contains('cove-${ip.replaceAll('.', '-')}')) {
        send(120);
      }
    }, onError: (Object _) => failed());
    send(120);
    timer = Timer.periodic(const Duration(seconds: 90), (_) => send(120));
  }

  void stop() {
    timer?.cancel();
    announce?.call(0);
    announce = null;
    socket?.close();
    socket = null;
  }
}
