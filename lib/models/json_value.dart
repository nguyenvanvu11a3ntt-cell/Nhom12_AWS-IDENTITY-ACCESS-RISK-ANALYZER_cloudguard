import 'dart:convert';

typedef JsonMap = Map<String, dynamic>;

JsonMap readJsonMap(Object? value) {
  if (value is Map) {
    return value.map((key, value) => MapEntry(key.toString(), value));
  }
  return <String, dynamic>{};
}

List<JsonMap> readJsonMapList(Object? value) {
  if (value is! List) return const <JsonMap>[];
  return value.whereType<Map>().map(readJsonMap).toList(growable: false);
}

String? readString(Object? value) {
  if (value == null) return null;
  final result = value.toString().trim();
  return result.isEmpty ? null : result;
}

int? readInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '');
}

double? readDouble(Object? value) {
  if (value is double) return value;
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '');
}

DateTime? readDateTime(Object? value) {
  final text = readString(value);
  return text == null ? null : DateTime.tryParse(text)?.toLocal();
}

String jsonValueForDisplay(Object? value) {
  if (value == null) return 'Không có dữ liệu';
  if (value is String) return value;
  try {
    return const JsonEncoder.withIndent('  ').convert(value);
  } on Object {
    return value.toString();
  }
}
