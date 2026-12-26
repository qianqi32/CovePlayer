import 'package:flutter/cupertino.dart' show CupertinoDynamicColor;
import 'package:flutter/material.dart';

import 'server.dart';

const serverIconBackground = CupertinoDynamicColor.withBrightness(
  color: Color(0xFFDCE0E7),
  darkColor: Color(0xFF393B42),
);

class ServerKindIcon extends StatelessWidget {
  const ServerKindIcon(
    this.kind, {
    super.key,
    this.size,
    this.fit = BoxFit.cover,
  });
  final ServerKind kind;
  final double? size;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/images/servers/${kind.name}.png',
    width: size,
    height: size,
    fit: fit,
  );
}
