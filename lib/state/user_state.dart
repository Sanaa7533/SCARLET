import 'package:flutter/foundation.dart';

class UserState {
  static final ValueNotifier<String> fullName = ValueNotifier('');
  static final ValueNotifier<String> avatarUrl = ValueNotifier('');
}
