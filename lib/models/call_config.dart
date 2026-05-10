import 'package:flutter/foundation.dart';
import 'saved_task.dart';

class InfoField {
  String key;
  String value;

  InfoField({this.key = '', this.value = ''});

  InfoField copyWith({String? key, String? value}) {
    return InfoField(
      key: key ?? this.key,
      value: value ?? this.value,
    );
  }

  Map<String, String> toMap() => {key: value};
}

class CallConfig extends ChangeNotifier {
  String _phoneNumber = '';
  String _taskInstructions = '';
  final List<InfoField> _infoFields = [InfoField()];
  bool _isLoading = false;

  /// Set when a saved task is loaded — tracks which task is currently open.
  String? _loadedTaskId;
  String? _loadedTaskName;

  String get phoneNumber => _phoneNumber;
  String get taskInstructions => _taskInstructions;
  List<InfoField> get infoFields => List.unmodifiable(_infoFields);
  bool get isLoading => _isLoading;

  /// The ID of the saved task currently loaded, or null if starting fresh.
  String? get loadedTaskId => _loadedTaskId;

  /// The name of the saved task currently loaded.
  String? get loadedTaskName => _loadedTaskName;

  /// Whether the form was populated from an existing saved task.
  bool get hasLoadedTask => _loadedTaskId != null;

  bool get isValid =>
      _phoneNumber.trim().length >= 10 &&
      _taskInstructions.trim().isNotEmpty;

  void setPhoneNumber(String value) {
    _phoneNumber = value;
    notifyListeners();
  }

  void setTaskInstructions(String value) {
    _taskInstructions = value;
    notifyListeners();
  }

  void updateFieldKey(int index, String key) {
    if (index >= 0 && index < _infoFields.length) {
      _infoFields[index].key = key;
      notifyListeners();
    }
  }

  void updateFieldValue(int index, String value) {
    if (index >= 0 && index < _infoFields.length) {
      _infoFields[index].value = value;
      notifyListeners();
    }
  }

  void addInfoField() {
    _infoFields.add(InfoField());
    notifyListeners();
  }

  void removeInfoField(int index) {
    if (_infoFields.length > 1) {
      _infoFields.removeAt(index);
      notifyListeners();
    }
  }

  void setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  Map<String, dynamic> toPayload() {
    final Map<String, String> info = {};
    for (final field in _infoFields) {
      if (field.key.trim().isNotEmpty) {
        info[field.key.trim()] = field.value.trim();
      }
    }
    return {
      'phone_number': _phoneNumber.trim(),
      'task': _taskInstructions.trim(),
      'info': info,
    };
  }

  void loadFromSavedTask(SavedTask task) {
    _phoneNumber = task.phoneNumber;
    _taskInstructions = task.taskInstructions;
    _infoFields.clear();
    if (task.infoFields.isEmpty) {
      _infoFields.add(InfoField());
    } else {
      _infoFields.addAll(
        task.infoFields.map((f) => InfoField(key: f.key, value: f.value)),
      );
    }
    _loadedTaskId = task.id;
    _loadedTaskName = task.name;
    _isLoading = false;
    notifyListeners();
  }

  void reset() {
    _phoneNumber = '';
    _taskInstructions = '';
    _infoFields.clear();
    _infoFields.add(InfoField());
    _loadedTaskId = null;
    _loadedTaskName = null;
    _isLoading = false;
    notifyListeners();
  }
}
