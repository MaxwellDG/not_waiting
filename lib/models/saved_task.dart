import 'dart:convert';
import 'call_config.dart';

class SavedTask {
  final String id;
  final String name;
  final String phoneNumber;
  final String taskInstructions;
  final List<InfoField> infoFields;
  final DateTime createdAt;

  const SavedTask({
    required this.id,
    required this.name,
    required this.phoneNumber,
    required this.taskInstructions,
    required this.infoFields,
    required this.createdAt,
  });

  SavedTask copyWith({String? name}) {
    return SavedTask(
      id: id,
      name: name ?? this.name,
      phoneNumber: phoneNumber,
      taskInstructions: taskInstructions,
      infoFields: infoFields,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'phoneNumber': phoneNumber,
        'taskInstructions': taskInstructions,
        'infoFields': infoFields
            .map((f) => {'key': f.key, 'value': f.value})
            .toList(),
        'createdAt': createdAt.toIso8601String(),
      };

  factory SavedTask.fromJson(Map<String, dynamic> json) => SavedTask(
        id: json['id'] as String,
        name: json['name'] as String,
        phoneNumber: json['phoneNumber'] as String,
        taskInstructions: json['taskInstructions'] as String,
        infoFields: (json['infoFields'] as List<dynamic>)
            .map((e) => InfoField(
                  key: e['key'] as String,
                  value: e['value'] as String,
                ))
            .toList(),
        createdAt: DateTime.parse(json['createdAt'] as String),
      );

  String toJsonString() => jsonEncode(toJson());

  factory SavedTask.fromJsonString(String s) =>
      SavedTask.fromJson(jsonDecode(s) as Map<String, dynamic>);
}
