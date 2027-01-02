import 'mcp_models.dart';

typedef McpNetwork = ({String name, String ip, String label, int priority});

final _virtual = RegExp(
  r'(^tun[0-9]*$|^tap|^wg|tailscale|wireguard|vpn|virtual|vmware|vbox|vethernet|hyper-v|docker|wsl|^utun|^ppp|^br-|^veth|zerotier|wintun|clash|虚拟)',
  caseSensitive: false,
);
final _cellular = RegExp(
  r'^(r?mnet|rmnet|ccmni|pdp|wwan|v4-rmnet|移动宽带|cellular)',
  caseSensitive: false,
);

List<McpNetwork> mcpNetworks(
  List<({String name, String ip})> interfaces,
  Map<String, String> types,
) {
  final results = <McpNetwork>[];
  for (final entry in interfaces) {
    final name = entry.name.toLowerCase();
    final kind = types[entry.ip];
    if (kind == 'mobile' || _cellular.hasMatch(name)) continue;
    final virtual = kind == 'vpn' || _virtual.hasMatch(name);
    if (!privateAddress(entry.ip) && !(virtual && overlayAddress(entry.ip))) {
      continue;
    }
    final (label, priority) = switch (kind) {
      _ when virtual => ('虚拟网络', 4),
      'wifi' => ('Wi-Fi', 0),
      'ethernet' => ('以太网', 1),
      _ when RegExp(r'^(wlan|wi-?fi|wl[pox]|无线)').hasMatch(name) => (
        'Wi-Fi',
        0,
      ),
      _ when RegExp(r'^(eth|en[pox]|以太网)').hasMatch(name) => ('以太网', 1),
      _ when RegExp(r'^(ap[0-9]|softap|swlan|热点)').hasMatch(name) => ('热点', 2),
      _ => ('局域网', 3),
    };
    results.add((
      name: entry.name,
      ip: entry.ip,
      label: label,
      priority: priority,
    ));
  }
  results.sort((a, b) {
    final order = a.priority.compareTo(b.priority);
    return order != 0 ? order : a.name.compareTo(b.name);
  });
  return results;
}

McpNetwork? selectMcpNetwork(List<McpNetwork> networks, String preferred) =>
    networks
        .where((n) => preferred.isEmpty ? n.priority < 4 : n.name == preferred)
        .firstOrNull;
