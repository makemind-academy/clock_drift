import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:mcp_server/mcp_server.dart';

import 'serve_bundle.dart';

/// drift_server — a building's door log, from sensors with their own clocks.
///
/// Each door sensor stamps its events with its own clock, and a board whose
/// clock was never set right can be seconds off. Ordered by those stamps, a
/// person seems to come through the loading bay before the office door they
/// walked through first. So the log is ordered by the time the server
/// received each event; the device's own stamp is kept beside it; and every
/// sensor's clock is compared with the server's at each heartbeat, so a
/// sensor more than 2 s off is flagged on screen. The sensors are
/// `../doors/doors`, a C stand-in — there is no hardware. The walk button
/// stands in for a person and is labelled so.
void main(List<String> args) async {
  // Relative paths below are the server folder's, wherever the server is started from.
  Directory.current = File.fromUri(Platform.script).parent.parent;
  const config = McpServerConfig(
    name: 'Clock Drift',
    version: '1.0.1',
    capabilities: ServerCapabilities(
      tools: ToolsCapability(listChanged: true),
      resources: ResourcesCapability(listChanged: true, subscribe: true),
    ),
  );
  final server = McpServer.createServer(config);
  final log = DriftServer(server)..register();
  registerBundleUi(server, '../clock_drift.mbd');
  final transport = McpServer.createStdioTransport().get();
  server.connect(transport);
  await log.start('../doors/doors');
  // A stdio server lives as long as its client: when the client closes
  // the connection, the process ends with it.
  await transport.onClose;
  exit(0);
}

class Event {
  Event(this.door, this.received, this.deviceMs);

  final String door;
  final DateTime received;
  final int deviceMs;
}

class DriftServer {
  DriftServer(this.server);

  final Server server;

  static const _uri = 'building://doors';
  static const _limit = 2000;
  static const _names = {'bay': 'loading-bay door', 'office': 'office door'};

  late Process _proc;
  final _drift = <String, int>{};
  final _events = <Event>[];

  Future<void> start(String path) async {
    _proc = await Process.start(path, const []);
    _proc.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
      final m = jsonDecode(line) as Map;
      final now = DateTime.now();
      if (m['tick'] == true) {
        for (final d in ['bay', 'office']) {
          _drift[d] = (m['${d}_ms'] as num).toInt() - now.millisecondsSinceEpoch;
        }
      } else {
        _events.add(Event(m['door'] as String, now, (m['device_ms'] as num).toInt()));
      }
      server.notifyResourceUpdated(_uri);
    });
  }

  String _clock(int ms) {
    final t = DateTime.fromMillisecondsSinceEpoch(ms);
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)}:${two(t.second)}.${(t.millisecond ~/ 100)}';
  }

  /// Signed seconds to one decimal; a drift that rounds to zero is +0.0, not −0.0.
  String _secs(int ms) {
    final shown = (ms.abs() / 1000).toStringAsFixed(1);
    return '${ms < 0 && shown != '0.0' ? '−' : '+'}$shown s';
  }

  Map<String, Object> state() {
    final byReceipt = List.of(_events);
    final byDevice = List.of(_events)..sort((a, b) => a.deviceMs.compareTo(b.deviceMs));
    return {
      'clocks': [
        for (final d in ['bay', 'office'])
          if (_drift.containsKey(d))
            {
              'line': '${_names[d]} clock ${_secs(_drift[d]!)}${_drift[d]!.abs() > _limit ? ' · OFF BY MORE THAN 2 s' : ''}',
              'off': _drift[d]!.abs() > _limit,
            }
      ],
      'log': [
        for (final e in byReceipt)
          {'line': '${_clock(e.received.millisecondsSinceEpoch)} ${_names[e.door]} opened · device said ${_clock(e.deviceMs)}'}
      ],
      'naive': _events.length < 2
          ? ''
          : 'ordered by the devices\' own clocks: ${byDevice.map((e) => _names[e.door]).join(' → ')}',
      'rule': 'Order by when the server received it · keep the device time beside it · flag a clock more than 2 s off',
      'source': 'C stand-in door sensors, no hardware',
    };
  }

  void register() {
    server.addResource(
      uri: _uri,
      name: 'Door log',
      description: 'Door events in the order received, and each sensor clock',
      mimeType: 'application/json',
      handler: (uri, params) async => ReadResourceResult(contents: [
        ResourceContentInfo(uri: _uri, mimeType: 'application/json', text: jsonEncode(state())),
      ]),
    );
    server.addTool(
      name: 'door.state',
      description: 'The log, as the resource shows it',
      inputSchema: const {'type': 'object', 'properties': {}},
      handler: (args) async => CallToolResult(content: [TextContent(text: jsonEncode(state()))]),
    );
    server.addTool(
      name: 'door.walk',
      description: 'Stand-in: a person goes through the office door, then the loading-bay door',
      inputSchema: const {'type': 'object', 'properties': {}},
      handler: (args) async {
        _proc.stdin.writeln('walk');
        return CallToolResult(content: [TextContent(text: jsonEncode(state()))]);
      },
    );
  }
}
