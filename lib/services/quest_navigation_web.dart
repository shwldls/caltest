import 'dart:js_interop';

@JS('window.location.assign')
external void _navigate(String path);

void openQuest() => _navigate('micu-quest/');
