// 根据变更的插件 JSON 创建或更新 plugins/index.json。
//
// 运行：
//   dart plugins/script/update_index.dart
//
// CI 环境变量（空格分隔路径）：
//   PLUGIN_CHANGED_FILES、PLUGIN_DELETED_FILES

import 'dart:convert';
import 'dart:io';

void main() {
  final pluginsDir = File(Platform.script.toFilePath()).parent.parent;
  final indexFile = File(
    '${pluginsDir.path}${Platform.pathSeparator}index.json',
  );

  final changed = _pathsFromEnv('PLUGIN_CHANGED_FILES');
  final deleted = _pathsFromEnv('PLUGIN_DELETED_FILES');

  final indexExists = indexFile.existsSync();
  if (!indexExists && changed.isEmpty && deleted.isEmpty) {
    stdout.writeln('No plugin JSON files changed, skipping index.json update');
    return;
  }

  List<dynamic> index;
  final originalContent = indexExists ? indexFile.readAsStringSync() : null;
  if (indexExists) {
    index = jsonDecode(originalContent!) as List<dynamic>;
  } else {
    index = [];
    stdout.writeln('Created empty ${indexFile.path}');
  }

  var removed = 0;
  for (final file in deleted) {
    if (!_isPluginJsonPath(file)) continue;
    final path = _basename(file);
    final before = index.length;
    index = index
        .where((e) => e is Map && (e['path'] as String? ?? '') != path)
        .toList();
    if (index.length < before) {
      stdout.writeln('Removed index entry for deleted plugin: $path');
      removed++;
    }
  }

  final updateTime = '${DateTime.now().millisecondsSinceEpoch}';
  var updated = 0;
  final updatedEntries = <Map<String, dynamic>>[];

  for (final file in changed) {
    if (_isIndexJson(file) || !_isPluginJsonPath(file)) continue;

    if (!File(file).existsSync()) {
      stdout.writeln(
        'File $file does not exist (deleted), already handled for index',
      );
      continue;
    }

    final plugin =
        jsonDecode(File(file).readAsStringSync()) as Map<String, dynamic>;
    final path = _basename(file);
    final name = plugin['name'] as String? ?? '';
    final version = plugin['version'] as String? ?? '';
    final icon = plugin['iconUrl'] as String? ?? '';
    final api = plugin['api']?.toString().trim() ?? '';

    stdout.writeln('Updating index for: $file');
    stdout.writeln('   Name: $name');
    stdout.writeln('   Version: $version');
    stdout.writeln('   Icon: $icon');
    stdout.writeln('   Api: $api');
    stdout.writeln('   Path: $path');
    stdout.writeln('   UpdateTime: $updateTime');

    final entry = <String, dynamic>{
      'name': name,
      'version': version,
      'icon': icon,
      'path': path,
      'updateTime': updateTime,
      // 客户端据此判断规则是否需要更高版本；未声明时不出现在目录里。
      if (api.isNotEmpty) 'api': api,
    };

    final existed = index.any(
      (e) => e is Map && (e['path'] as String? ?? '') == path,
    );
    if (existed) {
      stdout.writeln('   Updating existing entry for $path');
    } else {
      stdout.writeln('   Adding new entry for $path');
    }
    index.removeWhere((e) => e is Map && (e['path'] as String? ?? '') == path);
    updatedEntries.removeWhere((entry) => entry['path'] == path);
    updatedEntries.add(entry);
    updated++;
    stdout.writeln('');
  }

  // 新条目先放顶部，再统一按 updateTime 倒序；同一时间戳保持原顺序。
  index = _sortByUpdateTimeDescending([...updatedEntries, ...index]);

  final content = '${const JsonEncoder.withIndent('  ').convert(index)}\n';
  if (indexExists) {
    if (originalContent == content) {
      stdout.writeln(
        'index.json is already up to date '
        '($updated plugin(s) changed, $removed removed)',
      );
    } else {
      indexFile.writeAsStringSync(content);
      stdout.writeln(
        'Updated index.json ($updated plugin(s) changed, $removed removed)',
      );
    }
  } else {
    indexFile.createSync(recursive: true);
    indexFile.writeAsStringSync(content);
    stdout.writeln(
      'Created ${indexFile.path} ($updated plugin(s), $removed removed)',
    );
  }
}

List<dynamic> _sortByUpdateTimeDescending(List<dynamic> entries) {
  final originalOrder = <dynamic, int>{};
  for (var i = 0; i < entries.length; i++) {
    originalOrder[entries[i]] = i;
  }

  final sorted = [...entries];
  sorted.sort((a, b) {
    final timeComparison = _updateTime(b).compareTo(_updateTime(a));
    if (timeComparison != 0) return timeComparison;
    return (originalOrder[a] ?? 0).compareTo(originalOrder[b] ?? 0);
  });
  return sorted;
}

int _updateTime(dynamic entry) {
  if (entry is! Map) return -1;
  return int.tryParse(entry['updateTime']?.toString() ?? '') ?? -1;
}

List<String> _pathsFromEnv(String key) {
  final raw = Platform.environment[key];
  if (raw == null || raw.trim().isEmpty) return [];
  return raw.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
}

bool _isIndexJson(String path) => _basename(path) == 'index.json';

bool _isPluginJsonPath(String path) {
  final normalized = path.replaceAll('\\', '/');
  return normalized.startsWith('plugins/') &&
      normalized.endsWith('.json') &&
      !_isIndexJson(path);
}

String _basename(String path) {
  final normalized = path.replaceAll('\\', '/');
  final segments = normalized.split('/').where((s) => s.isNotEmpty);
  return segments.isEmpty ? path : segments.last;
}
